# Gera icon.ico e icon.png a partir da imagem do rato
# Remove o fundo xadrez (flood fill a partir das bordas)

Add-Type -AssemblyName System.Drawing

$code = @'
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public static class IconTool
{
    public static Bitmap RemoveBg(Bitmap src, int lightThreshold)
    {
        int w = src.Width, h = src.Height;
        var bmp = new Bitmap(w, h, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(bmp)) { g.DrawImage(src, 0, 0, w, h); }

        var rect = new Rectangle(0, 0, w, h);
        var data = bmp.LockBits(rect, ImageLockMode.ReadWrite, PixelFormat.Format32bppArgb);
        int stride = data.Stride;
        byte[] buf = new byte[stride * h];
        Marshal.Copy(data.Scan0, buf, 0, buf.Length);

        bool[] seen = new bool[w * h];
        var q = new Queue<int>();

        Func<int, int, bool> isLight = (x, y) =>
        {
            int o = y * stride + x * 4;
            int b = buf[o], gg = buf[o + 1], r = buf[o + 2];
            int mx = Math.Max(r, Math.Max(gg, b));
            int mn = Math.Min(r, Math.Min(gg, b));
            return mx >= lightThreshold && (mx - mn) <= 26;
        };

        Action<int, int> push = null;
        push = (x, y) =>
        {
            if (x < 0 || y < 0 || x >= w || y >= h) return;
            int id = y * w + x;
            if (seen[id]) return;
            if (!isLight(x, y)) return;
            seen[id] = true;
            q.Enqueue(id);
        };

        for (int x = 0; x < w; x++) { push(x, 0); push(x, h - 1); }
        for (int y = 0; y < h; y++) { push(0, y); push(w - 1, y); }

        while (q.Count > 0)
        {
            int id = q.Dequeue();
            int x = id % w, y = id / w;
            int o = y * stride + x * 4;
            buf[o + 3] = 0;
            push(x - 1, y); push(x + 1, y); push(x, y - 1); push(x, y + 1);
        }

        Marshal.Copy(buf, 0, data.Scan0, buf.Length);
        bmp.UnlockBits(data);
        return Trim(bmp);
    }

    static Bitmap Trim(Bitmap src)
    {
        int w = src.Width, h = src.Height;
        int minX = w, minY = h, maxX = -1, maxY = -1;

        var data = src.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        int stride = data.Stride;
        byte[] buf = new byte[stride * h];
        Marshal.Copy(data.Scan0, buf, 0, buf.Length);
        src.UnlockBits(data);

        for (int y = 0; y < h; y++)
            for (int x = 0; x < w; x++)
                if (buf[y * stride + x * 4 + 3] > 8)
                {
                    if (x < minX) minX = x; if (x > maxX) maxX = x;
                    if (y < minY) minY = y; if (y > maxY) maxY = y;
                }

        if (maxX < 0) return src;

        int pad = 10;
        minX = Math.Max(0, minX - pad); minY = Math.Max(0, minY - pad);
        maxX = Math.Min(w - 1, maxX + pad); maxY = Math.Min(h - 1, maxY + pad);

        int side = Math.Max(maxX - minX + 1, maxY - minY + 1);
        int cx = (minX + maxX) / 2, cy = (minY + maxY) / 2;
        int sx = cx - side / 2, sy = cy - side / 2;
        if (sx < 0) sx = 0; if (sy < 0) sy = 0;
        if (sx + side > w) side = w - sx;
        if (sy + side > h) side = h - sy;

        var outBmp = new Bitmap(side, side, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(outBmp))
        {
            g.Clear(Color.Transparent);
            g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic;
            g.DrawImage(src, new Rectangle(0, 0, side, side), new Rectangle(sx, sy, side, side), GraphicsUnit.Pixel);
        }
        return outBmp;
    }

    public static void SaveIco(Bitmap bmp, string path, int[] sizes)
    {
        var pngs = new List<byte[]>();
        foreach (int s in sizes)
        {
            using (var b = new Bitmap(s, s, PixelFormat.Format32bppArgb))
            using (var g = Graphics.FromImage(b))
            {
                g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic;
                g.PixelOffsetMode = System.Drawing.Drawing2D.PixelOffsetMode.HighQuality;
                g.Clear(Color.Transparent);
                g.DrawImage(bmp, 0, 0, s, s);
                using (var p = new MemoryStream()) { b.Save(p, ImageFormat.Png); pngs.Add(p.ToArray()); }
            }
        }

        var ms = new MemoryStream();
        var bw = new BinaryWriter(ms);
        bw.Write((ushort)0);
        bw.Write((ushort)1);
        bw.Write((ushort)sizes.Length);

        int offset = 6 + 16 * sizes.Length;
        for (int i = 0; i < sizes.Length; i++)
        {
            int s = sizes[i];
            bw.Write((byte)(s >= 256 ? 0 : s));
            bw.Write((byte)(s >= 256 ? 0 : s));
            bw.Write((byte)0);
            bw.Write((byte)0);
            bw.Write((ushort)1);
            bw.Write((ushort)32);
            bw.Write((uint)pngs[i].Length);
            bw.Write((uint)offset);
            offset += pngs[i].Length;
        }
        foreach (var p in pngs) bw.Write(p);
        bw.Flush();
        File.WriteAllBytes(path, ms.ToArray());
        bw.Dispose();
        ms.Dispose();
    }
}
'@

Add-Type -TypeDefinition $code -ReferencedAssemblies @('System.dll','System.Core.dll','System.Drawing.dll')

$dir = $PSScriptRoot
$entrada = if ($args.Count -ge 1) { $args[0] } else { Join-Path $dir 'icon-original.png' }
$png = Join-Path $dir 'icon.png'
$ico = Join-Path $dir 'icon.ico'

$src = [System.Drawing.Bitmap]::FromFile($entrada)
"Original: $($src.Width)x$($src.Height)"

$limpo = [IconTool]::RemoveBg($src, 195)
"Recortado: $($limpo.Width)x$($limpo.Height)"
$limpo.Save($png, [System.Drawing.Imaging.ImageFormat]::Png)

[IconTool]::SaveIco($limpo, $ico, @(16, 24, 32, 48, 64, 128, 256))

$src.Dispose()
$limpo.Dispose()

Get-Item $png, $ico | Select-Object Name, Length, LastWriteTime | Format-Table -AutoSize
