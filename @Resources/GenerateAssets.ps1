# Generates 9-slice photorealistic paper substrates + separate fastener PNGs for MyGlassDashboard
# Every slice uses consistent padding: Left=40, Top=36, Right=36, Bottom=44
# The stretchable middle band is kept vertically uniform so cards grow/shrink with ZERO seams.

$ErrorActionPreference = 'Stop'

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$OutDir = Join-Path $ScriptDir 'Images'
$PreviewDir = Join-Path $env:TEMP 'MyGlassDashboard-Preview'

New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
New-Item -ItemType Directory -Force -Path $PreviewDir | Out-Null

$csharp = @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.IO;
using System.Runtime.InteropServices;

public static class MoodboardSliceGen
{
    public const int PadL = 40;
    public const int PadT = 36;
    public const int PadR = 36;
    public const int PadB = 44;

    public struct SliceSpec
    {
        public string Name;
        public int PaperW, PaperH;
        public int MarginTop, MarginBottom; // For 9-slice info
        public Color ColorLeft, ColorRight;
        public int TextureKind; // 0=kraft, 1=cotton, 2=linen, 3=blush, 4=sage, 5=polaroid
        public float TextureStrength;
        public bool HasLeafShadow;
        public bool IsPolaroid;
        public int Seed;
    }

    static double Clamp(double v, double lo, double hi)
    {
        return v < lo ? lo : (v > hi ? hi : v);
    }

    static byte ClampByte(double v)
    {
        if (v <= 0) return 0;
        if (v >= 255) return 255;
        return (byte)(v + 0.5);
    }

    static void BoxBlurH(float[] src, float[] dst, int w, int h, int r)
    {
        if (r <= 0) { Array.Copy(src, dst, src.Length); return; }
        float inv = 1f / (2 * r + 1);
        for (int y = 0; y < h; y++)
        {
            int row = y * w;
            float sum = src[row] * (r + 1);
            for (int i = 1; i <= r; i++)
                sum += src[row + Math.Min(i, w - 1)];
            for (int x = 0; x < w; x++)
            {
                dst[row + x] = sum * inv;
                int xAdd = Math.Min(x + r + 1, w - 1);
                int xSub = Math.Max(x - r, 0);
                sum += src[row + xAdd] - src[row + xSub];
            }
        }
    }

    static void BoxBlurV(float[] src, float[] dst, int w, int h, int r)
    {
        if (r <= 0) { Array.Copy(src, dst, src.Length); return; }
        float inv = 1f / (2 * r + 1);
        for (int x = 0; x < w; x++)
        {
            float sum = src[x] * (r + 1);
            for (int i = 1; i <= r; i++)
                sum += src[Math.Min(i, h - 1) * w + x];
            for (int y = 0; y < h; y++)
            {
                dst[y * w + x] = sum * inv;
                int yAdd = Math.Min(y + r + 1, h - 1);
                int ySub = Math.Max(y - r, 0);
                sum += src[yAdd * w + x] - src[ySub * w + x];
            }
        }
    }

    static float[] GaussianBlur(float[] src, int w, int h, double sigma)
    {
        int[] boxes = new int[3];
        double wIdeal = Math.Sqrt((12.0 * sigma * sigma / 3.0) + 1.0);
        int wl = (int)Math.Floor(wIdeal);
        if (wl % 2 == 0) wl--;
        int wu = wl + 2;
        double mIdeal = (12.0 * sigma * sigma - 3.0 * wl * wl - 12.0 * wl - 9.0) / (-4.0 * wl - 4.0);
        int m = (int)Math.Round(mIdeal);
        for (int i = 0; i < 3; i++)
            boxes[i] = i < m ? (wl - 1) / 2 : (wu - 1) / 2;

        float[] a = new float[src.Length];
        float[] b = new float[src.Length];
        Array.Copy(src, a, src.Length);
        for (int i = 0; i < 3; i++)
        {
            BoxBlurH(a, b, w, h, Math.Max(0, boxes[i]));
            BoxBlurV(b, a, w, h, Math.Max(0, boxes[i]));
        }
        return a;
    }

    static double ValueNoise(double x, double y, int seed)
    {
        int xi = (int)Math.Floor(x);
        int yi = (int)Math.Floor(y);
        double xf = x - xi;
        double yf = y - yi;
        double u = xf * xf * (3 - 2 * xf);
        double v = yf * yf * (3 - 2 * yf);
        double n00 = Hash2D(xi, yi, seed);
        double n10 = Hash2D(xi + 1, yi, seed);
        double n01 = Hash2D(xi, yi + 1, seed);
        double n11 = Hash2D(xi + 1, yi + 1, seed);
        double nx0 = n00 + (n10 - n00) * u;
        double nx1 = n01 + (n11 - n01) * u;
        return nx0 + (nx1 - nx0) * v;
    }

    static double Hash2D(int x, int y, int seed)
    {
        unchecked
        {
            int n = x * 374761393 + y * 668265263 + seed * 1442695041;
            n = (n ^ (n >> 13)) * 1274126177;
            n = n ^ (n >> 16);
            return (n & 0x7fffffff) / (double)0x7fffffff;
        }
    }

    static GraphicsPath RoundedRect(float x, float y, float w, float h, float r)
    {
        GraphicsPath p = new GraphicsPath();
        float d = r * 2f;
        p.AddArc(x, y, d, d, 180, 90);
        p.AddArc(x + w - d, y, d, d, 270, 90);
        p.AddArc(x + w - d, y + h - d, d, d, 0, 90);
        p.AddArc(x, y + h - d, d, d, 90, 90);
        p.CloseFigure();
        return p;
    }

    static float[] ExtractAlpha(Bitmap bmp)
    {
        int w = bmp.Width, h = bmp.Height;
        float[] alpha = new float[w * h];
        Rectangle rect = new Rectangle(0, 0, w, h);
        BitmapData data = bmp.LockBits(rect, ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        int stride = data.Stride;
        byte[] buf = new byte[Math.Abs(stride) * h];
        Marshal.Copy(data.Scan0, buf, 0, buf.Length);
        bmp.UnlockBits(data);
        for (int y = 0; y < h; y++)
        {
            int row = y * stride;
            int outRow = y * w;
            for (int x = 0; x < w; x++)
                alpha[outRow + x] = buf[row + x * 4 + 3] / 255f;
        }
        return alpha;
    }

    static Bitmap ShadowFromAlpha(float[] field, int w, int h, int r, int g, int b, float maxAlpha)
    {
        Bitmap bmp = new Bitmap(w, h, PixelFormat.Format32bppArgb);
        Rectangle rect = new Rectangle(0, 0, w, h);
        BitmapData data = bmp.LockBits(rect, ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
        int stride = data.Stride;
        byte[] buf = new byte[Math.Abs(stride) * h];
        for (int y = 0; y < h; y++)
        {
            int row = y * stride;
            int inRow = y * w;
            for (int x = 0; x < w; x++)
            {
                byte ab = ClampByte(field[inRow + x] * maxAlpha);
                int idx = row + x * 4;
                if (ab != 0)
                {
                    buf[idx] = (byte)b;
                    buf[idx + 1] = (byte)g;
                    buf[idx + 2] = (byte)r;
                    buf[idx + 3] = ab;
                }
            }
        }
        Marshal.Copy(buf, 0, data.Scan0, buf.Length);
        bmp.UnlockBits(data);
        return bmp;
    }

    // Builds seamless 9-slice paper texture:
    // Horizontal gradient (upper-right sunlit -> left slightly shaded) stays constant vertically
    // in the stretchable middle band, while top/bottom slices fade smoothly into soft subtle grain.
    static Bitmap BuildSeamlessPaper(SliceSpec spec)
    {
        int pw = spec.PaperW;
        int ph = spec.PaperH;
        int canvasH = PadT + ph + PadB;
        int midStart = spec.MarginTop - PadT;            // local Y inside paper
        int midEnd = ph - (spec.MarginBottom - PadB);    // local Y inside paper

        Bitmap bmp = new Bitmap(pw, ph, PixelFormat.Format32bppArgb);
        Rectangle rect = new Rectangle(0, 0, pw, ph);
        BitmapData data = bmp.LockBits(rect, ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
        int stride = data.Stride;
        byte[] buf = new byte[Math.Abs(stride) * ph];
        Random rng = new Random(spec.Seed);

        // Precompute subtle kraft flecks (fade them gently near top/bottom of middle band so stretching never streaks)
        double[] flecks = new double[pw * ph];
        if (spec.TextureKind == 0)
        {
            int count = (pw * ph) / 115;
            for (int i = 0; i < count; i++)
            {
                int fx = rng.Next(pw);
                int fy = rng.Next(ph);
                // Keep flecks out of the stretchable middle band so stretching doesn't draw vertical bars
                if (fy >= midStart - 2 && fy <= midEnd + 2) continue;
                double dark = -(0.45 + rng.NextDouble() * 0.85);
                flecks[fy * pw + fx] = dark;
                if (fx + 1 < pw && rng.NextDouble() < 0.45)
                    flecks[fy * pw + fx + 1] = dark * 0.6;
            }
        }

        double rL = spec.ColorLeft.R, gL = spec.ColorLeft.G, bL = spec.ColorLeft.B;
        double rR = spec.ColorRight.R, gR = spec.ColorRight.G, bR = spec.ColorRight.B;

        for (int y = 0; y < ph; y++)
        {
            int row = y * stride;
            // Weight = 0 inside stretchable middle band (only horizontal texture allowed -> 100% seamless!)
            // Weight ramps smoothly 0 -> 1 inside top & bottom fixed caps
            double yVarWeight = 0.0;
            if (y < midStart)
                yVarWeight = Clamp((midStart - y) / 14.0, 0.0, 1.0);
            else if (y > midEnd)
                yVarWeight = Clamp((y - midEnd) / 14.0, 0.0, 1.0);

            // Very soft top brightness & bottom shading strictly inside the fixed caps
            double topLift = (y < midStart) ? Math.Pow(1.0 - y / (double)Math.Max(1, midStart), 2.0) * 3.5 : 0.0;
            double botShade = (y > midEnd) ? Math.Pow((y - midEnd) / (double)Math.Max(1, ph - midEnd), 2.0) * 4.5 : 0.0;

            for (int x = 0; x < pw; x++)
            {
                double nx = x / (double)Math.Max(1, pw - 1);
                // Smooth horizontal gradient matching upper-right sunlight
                double cr = rL + (rR - rL) * nx + topLift - botShade;
                double cg = gL + (gR - gL) * nx + topLift - botShade;
                double cb = bL + (bR - bL) * nx + topLift - botShade;

                // Gentle smooth horizontal paper tone variation (zero vertical pinstriping when stretched!)
                double hGrain = (ValueNoise(x * 0.025, 1.7, spec.Seed + 19) - 0.5) * 1.9;
                double delta = hGrain * spec.TextureStrength;

                // Full 2D tactile grain faded out smoothly across the stretchable seam
                if (yVarWeight > 0.001)
                {
                    double macro2d = (ValueNoise(x * 0.03, y * 0.03, spec.Seed + 11) - 0.5) * 3.2;
                    double mid2d = (ValueNoise(x * 0.14, y * 0.14, spec.Seed + 37) - 0.5) * 2.8;
                    double fine2d = (Hash2D(x, y, spec.Seed + 71) - 0.5) * 3.8;
                    delta += (macro2d + mid2d + fine2d) * spec.TextureStrength * yVarWeight;
                }

                if (spec.TextureKind == 0) // Kraft
                {
                    delta += flecks[y * pw + x] * 11.0;
                }
                else if (spec.TextureKind == 2) // Linen weave (very subtle so it never stripes!)
                {
                    double weaveX = Math.Sin(x * 1.45) * 0.35;
                    double weaveY = Math.Sin(y * 1.45) * 0.85 * yVarWeight;
                    delta += (weaveX + weaveY) * spec.TextureStrength;
                }
                else if (spec.TextureKind == 5) // Polaroid soft diagonal gloss inside fixed top cap
                {
                    if (y < midStart)
                    {
                        double ny = y / (double)Math.Max(1, midStart);
                        double sheen = Math.Exp(-Math.Pow((nx * 0.75 + ny * 0.55 - 0.34) / 0.24, 2.0)) * 5.0;
                        delta = delta * 0.45 + sheen * yVarWeight;
                    }
                    else
                    {
                        delta *= 0.45;
                    }
                }

                // Subtle dappled leaf shadow strictly inside upper-right of Projects fixed top cap!
                if (spec.HasLeafShadow && y < midStart - 2)
                {
                    double ny = y / (double)Math.Max(1.0, midStart - 2.0);
                    double fadeOut = Clamp((midStart - 2 - y) / 14.0, 0.0, 1.0);
                    double ls1 = Math.Exp(-Math.Pow(((nx - 0.88) * 1.7 + (ny - 0.28) * 0.5) / 0.26, 2.0)
                                          - Math.Pow(((nx - 0.88) * -0.5 + (ny - 0.28) * 1.7) / 0.68, 2.0));
                    double ls2 = Math.Exp(-Math.Pow(((nx - 0.68) * 2.0 + (ny - 0.10) * 0.4) / 0.22, 2.0)
                                          - Math.Pow(((nx - 0.68) * -0.4 + (ny - 0.10) * 2.0) / 0.58, 2.0));
                    double leaf = Clamp(ls1 * 0.72 + ls2 * 0.58, 0.0, 1.0) * fadeOut;
                    double dark = leaf * 16.0;
                    cr -= dark * 1.04;
                    cg -= dark * 1.01;
                    cb -= dark * 0.94;
                }

                // Subtle left/right vertical edge shading
                if (x < 2) { cr -= 1.8; cg -= 1.8; cb -= 1.8; }
                cr += delta; cg += delta; cb += delta;

                int idx = row + x * 4;
                buf[idx] = ClampByte(cb);
                buf[idx + 1] = ClampByte(cg);
                buf[idx + 2] = ClampByte(cr);
                buf[idx + 3] = 255;
            }
        }
        Marshal.Copy(buf, 0, data.Scan0, buf.Length);
        bmp.UnlockBits(data);
        return bmp;
    }

    static void DrawPolaroidWindow(Graphics g, float x0, float y0, float w, int seed)
    {
        float bx = 15f, by = 15f;
        float iw = w - bx * 2f; // 242
        float ih = 154f;
        float ix = x0 + bx;
        float iy = y0 + by;
        int iwi = (int)Math.Round(iw);
        int ihi = (int)Math.Round(ih);

        using (Bitmap photo = new Bitmap(iwi, ihi, PixelFormat.Format32bppArgb))
        {
            Rectangle r = new Rectangle(0, 0, iwi, ihi);
            BitmapData pd = photo.LockBits(r, ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
            int stride = pd.Stride;
            byte[] buf = new byte[Math.Abs(stride) * ihi];
            for (int y = 0; y < ihi; y++)
            {
                double ny = y / (double)(ihi - 1);
                int row = y * stride;
                for (int x = 0; x < iwi; x++)
                {
                    double nx = x / (double)(iwi - 1);
                    double dx = (nx - 0.5) * 2.0;
                    double dy = (ny - 0.45) * 2.0;
                    double vig = Clamp(Math.Sqrt(dx * dx * 0.85 + dy * dy * 1.0), 0.0, 1.4);
                    double t = Clamp(0.5 * ny + 0.35 * (1.0 - nx) + 0.35 * vig * vig, 0.0, 1.0);
                    double innerTop = Math.Exp(-y / 5.5) * 14.0;
                    double innerLeft = Math.Exp(-x / 5.5) * 10.0;
                    double grain = (Hash2D(x, y, seed + 313) - 0.5) * 4.5;
                    double cloud = (ValueNoise(x * 0.018, y * 0.018, seed + 409) - 0.5) * 6.5;

                    double cr = 224 + (198 - 224) * t - innerTop - innerLeft + grain + cloud;
                    double cg = 213 + (182 - 213) * t - innerTop - innerLeft + grain + cloud;
                    double cb = 197 + (162 - 197) * t - innerTop - innerLeft + grain + cloud;

                    int idx = row + x * 4;
                    buf[idx] = ClampByte(cb);
                    buf[idx + 1] = ClampByte(cg);
                    buf[idx + 2] = ClampByte(cr);
                    buf[idx + 3] = 255;
                }
            }
            Marshal.Copy(buf, 0, pd.Scan0, buf.Length);
            photo.UnlockBits(pd);
            g.DrawImage(photo, ix, iy, iw, ih);
        }

        // 3D recessed window inner bevel
        using (Pen darkEdge = new Pen(Color.FromArgb(115, 120, 106, 90), 1.2f))
        {
            g.DrawLine(darkEdge, ix, iy, ix + iw, iy);
            g.DrawLine(darkEdge, ix, iy, ix, iy + ih);
        }
        using (Pen lightEdge = new Pen(Color.FromArgb(175, 255, 253, 248), 1.1f))
        {
            g.DrawLine(lightEdge, ix, iy + ih, ix + iw, iy + ih);
            g.DrawLine(lightEdge, ix + iw, iy, ix + iw, iy + ih);
        }
    }

    public static Bitmap GenerateSlice(SliceSpec spec)
    {
        int W = PadL + spec.PaperW + PadR;
        int H = PadT + spec.PaperH + PadB;

        // 1) Crisp un-rotated paper mask for uniform 9-slice cast shadows
        Bitmap maskBmp = new Bitmap(W, H, PixelFormat.Format32bppArgb);
        using (Graphics mg = Graphics.FromImage(maskBmp))
        {
            mg.SmoothingMode = SmoothingMode.AntiAlias;
            mg.Clear(Color.Transparent);
            using (GraphicsPath rp = RoundedRect(PadL, PadT, spec.PaperW, spec.PaperH, 1.8f))
                mg.FillPath(Brushes.Black, rp);
        }
        float[] paperAlpha = ExtractAlpha(maskBmp);
        maskBmp.Dispose();

        // Consistent down-left shadow offsets (uniform vertically inside middle band!)
        float[] contactSrc = new float[W * H];
        float[] softSrc = new float[W * H];
        for (int y = 0; y < H; y++)
        {
            for (int x = 0; x < W; x++)
            {
                int cxSrc = x + 1, cySrc = y - 2;
                if (cxSrc >= 0 && cxSrc < W && cySrc >= 0 && cySrc < H)
                    contactSrc[y * W + x] = paperAlpha[cySrc * W + cxSrc];

                int sxSrc = x + 5, sySrc = y - 8;
                if (sxSrc >= 0 && sxSrc < W && sySrc >= 0 && sySrc < H)
                    softSrc[y * W + x] = paperAlpha[sySrc * W + sxSrc];
            }
        }
        float[] contactBlur = GaussianBlur(contactSrc, W, H, 2.2);
        float[] softBlur = GaussianBlur(softSrc, W, H, 8.0);

        Bitmap canvas = new Bitmap(W, H, PixelFormat.Format32bppArgb);
        using (Graphics g = Graphics.FromImage(canvas))
        {
            g.Clear(Color.Transparent);
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.CompositingMode = CompositingMode.SourceOver;

            using (Bitmap softSh = ShadowFromAlpha(softBlur, W, H, 36, 26, 19, 86f))
                g.DrawImage(softSh, 0, 0);
            using (Bitmap contactSh = ShadowFromAlpha(contactBlur, W, H, 28, 20, 14, 92f))
                g.DrawImage(contactSh, 0, 0);

            using (Bitmap paperBmp = BuildSeamlessPaper(spec))
            using (GraphicsPath clipPath = RoundedRect(PadL, PadT, spec.PaperW, spec.PaperH, 1.8f))
            {
                g.SetClip(clipPath);
                g.DrawImage(paperBmp, PadL, PadT, spec.PaperW, spec.PaperH);
                if (spec.IsPolaroid)
                    DrawPolaroidWindow(g, PadL, PadT, spec.PaperW, spec.Seed);
                g.ResetClip();

                // Sunlit top & right 1px cardstock edge highlight
                using (Pen hiPen = new Pen(Color.FromArgb(95, 255, 250, 240), 1.0f))
                {
                    g.DrawLine(hiPen, PadL + 2, PadT + 0.5f, PadL + spec.PaperW - 2, PadT + 0.5f);
                    g.DrawLine(hiPen, PadL + spec.PaperW - 0.5f, PadT + 2, PadL + spec.PaperW - 0.5f, PadT + spec.PaperH - 2);
                }
                // Shaded bottom & left 1px cardstock thickness edge
                using (Pen loPen = new Pen(Color.FromArgb(65, 54, 42, 32), 1.0f))
                {
                    g.DrawLine(loPen, PadL + 2, PadT + spec.PaperH - 0.5f, PadL + spec.PaperW - 2, PadT + spec.PaperH - 0.5f);
                    g.DrawLine(loPen, PadL + 0.5f, PadT + 2, PadL + 0.5f, PadT + spec.PaperH - 2);
                }
            }
        }
        return canvas;
    }

    static Bitmap BuildWashiTape(float w, float h, Color tint, float angleDeg, int seed)
    {
        int outW = 104, outH = 44;
        Bitmap raw = new Bitmap((int)Math.Ceiling(w) + 16, (int)Math.Ceiling(h) + 16, PixelFormat.Format32bppArgb);
        int pad = 8;
        Random rng = new Random(seed);
        int ih = (int)Math.Ceiling(h);
        float[] leftEdge = new float[ih + 1];
        float[] rightEdge = new float[ih + 1];
        float lWalk = 0f, rWalk = 0f;
        for (int i = 0; i <= ih; i++)
        {
            lWalk = (float)Clamp(lWalk + (rng.NextDouble() - 0.5) * 2.3, -2.5, 3.0);
            rWalk = (float)Clamp(rWalk + (rng.NextDouble() - 0.5) * 2.3, -3.0, 2.5);
            leftEdge[i] = lWalk + (i % 3 == 0 ? 1.1f : -0.4f);
            rightEdge[i] = rWalk + ((i + 1) % 3 == 0 ? -1.1f : 0.4f);
        }

        Rectangle rect = new Rectangle(0, 0, raw.Width, raw.Height);
        BitmapData data = raw.LockBits(rect, ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
        int stride = data.Stride;
        byte[] buf = new byte[Math.Abs(stride) * raw.Height];
        for (int y = 0; y < raw.Height; y++)
        {
            float ly = y - pad;
            if (ly < -1f || ly > h + 1f) continue;
            int iy = (int)Clamp(Math.Round(ly), 0, ih);
            float xl = pad + leftEdge[iy];
            float xr = pad + w + rightEdge[iy];
            float topFade = (float)Clamp(Math.Min(ly + 0.6f, h + 0.6f - ly), 0.0, 1.0);
            int row = y * stride;
            for (int x = 0; x < raw.Width; x++)
            {
                float sideFade = (float)Clamp(Math.Min(x - xl + 0.6f, xr - x + 0.6f), 0.0, 1.0);
                float cov = topFade * sideFade;
                if (cov <= 0.01f) continue;

                double rib = (ValueNoise(x * 0.48, y * 0.09, seed + 51) - 0.5) * 14.0;
                double fibers = (ValueNoise(x * 0.11, y * 0.65, seed + 93) - 0.5) * 9.0;
                double crease = Math.Exp(-Math.Pow((ly / h - 0.52) / 0.14, 2.0)) * 9.0;
                double edgeHi = (Math.Abs(ly - 1.0) < 1.1 ? 8.0 : 0.0) - (Math.Abs(ly - (h - 1.0)) < 1.2 ? 10.0 : 0.0);
                double var = (Hash2D(x, y, seed + 137) - 0.5) * 6.0;
                double tearLift = (Math.Abs(x - xl) < 2.2 || Math.Abs(x - xr) < 2.2) ? 14.0 : 0.0;

                double cr = tint.R + rib + fibers * 0.7 + crease + edgeHi + var + tearLift;
                double cg = tint.G + rib + fibers * 0.7 + crease + edgeHi + var + tearLift;
                double cb = tint.B + rib + fibers * 0.7 + crease + edgeHi + var + tearLift;
                double aBase = tint.A * (0.93 + 0.07 * ValueNoise(x * 0.07, y * 0.12, seed + 177));
                if (Math.Abs(x - xl) < 3.0 || Math.Abs(x - xr) < 3.0) aBase *= 0.86;

                int idx = row + x * 4;
                buf[idx] = ClampByte(cb);
                buf[idx + 1] = ClampByte(cg);
                buf[idx + 2] = ClampByte(cr);
                buf[idx + 3] = ClampByte(aBase * cov);
            }
        }
        Marshal.Copy(buf, 0, data.Scan0, buf.Length);
        raw.UnlockBits(data);

        Bitmap outBmp = new Bitmap(outW, outH, PixelFormat.Format32bppArgb);
        float[] ta = ExtractAlpha(raw);
        float[] tBlur = GaussianBlur(ta, raw.Width, raw.Height, 1.5);
        using (Bitmap tapeSh = ShadowFromAlpha(tBlur, raw.Width, raw.Height, 36, 26, 18, 60f))
        using (Graphics g = Graphics.FromImage(outBmp))
        {
            g.Clear(Color.Transparent);
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
            g.TranslateTransform(outW * 0.5f, outH * 0.5f);
            g.RotateTransform(angleDeg);
            g.DrawImage(tapeSh, -raw.Width * 0.5f - 1.2f, -raw.Height * 0.5f + 1.8f);
            g.DrawImage(raw, -raw.Width * 0.5f, -raw.Height * 0.5f);
        }
        raw.Dispose();
        return outBmp;
    }

    static Bitmap BuildPushpin(float diameter, Color baseColor, int seed)
    {
        int size = 56;
        Bitmap bmp = new Bitmap(size, size, PixelFormat.Format32bppArgb);
        float cx = size * 0.5f, cy = size * 0.5f;
        float r = diameter * 0.5f;

        float[] shField = new float[size * size];
        float[] aoField = new float[size * size];
        for (int y = 0; y < size; y++)
        {
            for (int x = 0; x < size; x++)
            {
                float sx = (x - (cx - 5.5f)) / (r * 0.98f);
                float sy = (y - (cy + 8.5f)) / (r * 0.88f);
                if (sx * sx + sy * sy < 1.0f) shField[y * size + x] = 1.0f;
                float ax = (x - (cx - 1.2f)) / (r * 1.02f);
                float ay = (y - (cy + 2.0f)) / (r * 1.02f);
                if (ax * ax + ay * ay < 1.0f) aoField[y * size + x] = 1.0f;
            }
        }
        float[] shBlur = GaussianBlur(shField, size, size, 3.2);
        float[] aoBlur = GaussianBlur(aoField, size, size, 1.3);

        using (Graphics g = Graphics.FromImage(bmp))
        {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.CompositingMode = CompositingMode.SourceOver;
            using (Bitmap shBmp = ShadowFromAlpha(shBlur, size, size, 34, 24, 17, 108f))
                g.DrawImage(shBmp, 0, 0);
            using (Bitmap aoBmp = ShadowFromAlpha(aoBlur, size, size, 28, 20, 14, 118f))
                g.DrawImage(aoBmp, 0, 0);
        }

        Rectangle rect = new Rectangle(0, 0, size, size);
        BitmapData data = bmp.LockBits(rect, ImageLockMode.ReadWrite, PixelFormat.Format32bppArgb);
        int stride = data.Stride;
        byte[] buf = new byte[Math.Abs(stride) * size];
        Marshal.Copy(data.Scan0, buf, 0, buf.Length);

        double lx = 0.46, ly = -0.56, lz = 0.69;
        double hx = 0.46, hy = -0.56, hz = 1.69;
        double hLen = Math.Sqrt(hx * hx + hy * hy + hz * hz);
        hx /= hLen; hy /= hLen; hz /= hLen;

        for (int y = 0; y < size; y++)
        {
            int row = y * stride;
            for (int x = 0; x < size; x++)
            {
                double dx = (x - cx) / r, dy = (y - cy) / r;
                double dist = Math.Sqrt(dx * dx + dy * dy);
                if (dist > 1.07) continue;
                double cov = Clamp((1.03 - dist) * r, 0.0, 1.0);
                if (cov <= 0.001) continue;

                double cd = Math.Min(dist, 0.999);
                double nz = Math.Sqrt(Math.Max(0.0, 1.0 - cd * cd * 0.92));
                double nLen = Math.Sqrt(dx * dx + dy * dy + nz * nz);
                double nx = dx / nLen, ny = dy / nLen; nz /= nLen;

                double diff = Math.Max(0.0, nx * lx + ny * ly + nz * lz);
                double spec = Math.Pow(Math.Max(0.0, nx * hx + ny * hy + nz * hz), 26.0);
                double bounce = Math.Max(0.0, -(nx * lx + ny * ly)) * 0.14 * cd;
                double grain = Math.Sin((dx * 7.5 + dy * 1.4) + ValueNoise(x * 0.15, y * 0.15, seed) * 1.8) * 3.5;
                double rim = dist > 0.84 ? (dist - 0.84) / 0.2 * 22.0 : 0.0;

                double shade = 0.56 + 0.56 * diff + bounce;
                double pr = baseColor.R * shade + spec * 78.0 + grain - rim;
                double pg = baseColor.G * shade + spec * 72.0 + grain * 0.9 - rim;
                double pb = baseColor.B * shade + spec * 58.0 + grain * 0.75 - rim;

                int idx = row + x * 4;
                double dstA = buf[idx + 3] / 255.0;
                double outA = cov + dstA * (1.0 - cov);
                if (outA > 0.001)
                {
                    buf[idx] = ClampByte((pb * cov + buf[idx] * dstA * (1.0 - cov)) / outA);
                    buf[idx + 1] = ClampByte((pg * cov + buf[idx + 1] * dstA * (1.0 - cov)) / outA);
                    buf[idx + 2] = ClampByte((pr * cov + buf[idx + 2] * dstA * (1.0 - cov)) / outA);
                    buf[idx + 3] = ClampByte(outA * 255.0);
                }
            }
        }
        Marshal.Copy(buf, 0, data.Scan0, buf.Length);
        bmp.UnlockBits(data);
        return bmp;
    }

    static void Draw9Slice(Graphics g, Bitmap src, int dstX, int dstY, int dstW, int dstH, int mL, int mT, int mR, int mB)
    {
        int sw = src.Width, sh = src.Height;
        int smW = sw - mL - mR, smH = sh - mT - mB;
        int dmW = dstW - mL - mR, dmH = dstH - mT - mB;

        // 9 regions (stretch vertically only; widths match 1:1)
        g.DrawImage(src, new Rectangle(dstX, dstY, mL, mT), new Rectangle(0, 0, mL, mT), GraphicsUnit.Pixel);
        g.DrawImage(src, new Rectangle(dstX + mL, dstY, dmW, mT), new Rectangle(mL, 0, smW, mT), GraphicsUnit.Pixel);
        g.DrawImage(src, new Rectangle(dstX + mL + dmW, dstY, mR, mT), new Rectangle(mL + smW, 0, mR, mT), GraphicsUnit.Pixel);

        g.DrawImage(src, new Rectangle(dstX, dstY + mT, mL, dmH), new Rectangle(0, mT, mL, smH), GraphicsUnit.Pixel);
        g.DrawImage(src, new Rectangle(dstX + mL, dstY + mT, dmW, dmH), new Rectangle(mL, mT, smW, smH), GraphicsUnit.Pixel);
        g.DrawImage(src, new Rectangle(dstX + mL + dmW, dstY + mT, mR, dmH), new Rectangle(mL + smW, mT, mR, smH), GraphicsUnit.Pixel);

        g.DrawImage(src, new Rectangle(dstX, dstY + mT + dmH, mL, mB), new Rectangle(0, mT + smH, mL, mB), GraphicsUnit.Pixel);
        g.DrawImage(src, new Rectangle(dstX + mL, dstY + mT + dmH, dmW, mB), new Rectangle(mL, mT + smH, smW, mB), GraphicsUnit.Pixel);
        g.DrawImage(src, new Rectangle(dstX + mL + dmW, dstY + mT + dmH, mR, mB), new Rectangle(mL + smW, mT + smH, mR, mB), GraphicsUnit.Pixel);
    }

    public static void GenerateAll(string outDir, string previewPath)
    {
        SliceSpec[] specs = new SliceSpec[]
        {
            new SliceSpec {
                Name = "slice_classnotes", PaperW = 296, PaperH = 160,
                MarginTop = 56, MarginBottom = 60,
                ColorLeft = Color.FromArgb(173, 138, 116), ColorRight = Color.FromArgb(186, 151, 128),
                TextureKind = 0, TextureStrength = 1.0f, Seed = 101
            },
            new SliceSpec {
                Name = "slice_todo", PaperW = 216, PaperH = 180,
                MarginTop = 56, MarginBottom = 60,
                ColorLeft = Color.FromArgb(242, 235, 222), ColorRight = Color.FromArgb(251, 247, 238),
                TextureKind = 1, TextureStrength = 0.9f, Seed = 202
            },
            new SliceSpec {
                Name = "slice_projects", PaperW = 282, PaperH = 170,
                MarginTop = 76, MarginBottom = 60,
                ColorLeft = Color.FromArgb(208, 194, 173), ColorRight = Color.FromArgb(221, 209, 191),
                TextureKind = 2, TextureStrength = 0.95f, HasLeafShadow = true, Seed = 303
            },
            new SliceSpec {
                Name = "slice_quote", PaperW = 236, PaperH = 140,
                MarginTop = 56, MarginBottom = 60,
                ColorLeft = Color.FromArgb(224, 198, 181), ColorRight = Color.FromArgb(234, 213, 198),
                TextureKind = 3, TextureStrength = 0.85f, Seed = 404
            },
            new SliceSpec {
                Name = "slice_wip", PaperW = 244, PaperH = 140,
                MarginTop = 56, MarginBottom = 60,
                ColorLeft = Color.FromArgb(130, 134, 122), ColorRight = Color.FromArgb(144, 148, 136),
                TextureKind = 4, TextureStrength = 0.95f, Seed = 505
            },
            new SliceSpec {
                Name = "slice_photo", PaperW = 272, PaperH = 210,
                MarginTop = 210, MarginBottom = 56,
                ColorLeft = Color.FromArgb(244, 239, 229), ColorRight = Color.FromArgb(252, 249, 242),
                TextureKind = 5, TextureStrength = 0.7f, IsPolaroid = true, Seed = 606
            }
        };

        Bitmap[] slices = new Bitmap[specs.Length];
        for (int i = 0; i < specs.Length; i++)
        {
            slices[i] = GenerateSlice(specs[i]);
            slices[i].Save(Path.Combine(outDir, specs[i].Name + ".png"), ImageFormat.Png);
        }

        // Fasteners (separate 1:1 PNGs layered on top of cards)
        Bitmap tapeCream = BuildWashiTape(78f, 22f, Color.FromArgb(196, 232, 221, 199), 3.0f, 811);
        Bitmap tapeKraft = BuildWashiTape(76f, 22f, Color.FromArgb(190, 204, 186, 162), -2.8f, 822);
        Bitmap tapeIvory = BuildWashiTape(74f, 21f, Color.FromArgb(192, 228, 220, 200), 2.4f, 833);
        Bitmap pinWood = BuildPushpin(22f, Color.FromArgb(215, 195, 160), 911);
        Bitmap pinBrass = BuildPushpin(21f, Color.FromArgb(214, 196, 164), 922);

        tapeCream.Save(Path.Combine(outDir, "tape_cream.png"), ImageFormat.Png);
        tapeKraft.Save(Path.Combine(outDir, "tape_kraft.png"), ImageFormat.Png);
        tapeIvory.Save(Path.Combine(outDir, "tape_ivory.png"), ImageFormat.Png);
        pinWood.Save(Path.Combine(outDir, "pin_wood.png"), ImageFormat.Png);
        pinBrass.Save(Path.Combine(outDir, "pin_brass.png"), ImageFormat.Png);

        // QA preview: left side shows normal heights, right side shows stretched heights (proves zero seams!)
        int pw = 950, ph = 660;
        Bitmap preview = new Bitmap(pw, ph, PixelFormat.Format32bppArgb);
        using (Graphics g = Graphics.FromImage(preview))
        {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
            using (LinearGradientBrush wall = new LinearGradientBrush(
                new Rectangle(0, 0, pw, ph),
                Color.FromArgb(142, 125, 108), Color.FromArgb(116, 100, 86), 135f))
                g.FillRectangle(wall, 0, 0, pw, ph);

            // Col 1: Class (normal) + Quote (normal)
            Draw9Slice(g, slices[0], 42 - PadL, 58 - PadT, 296 + PadL + PadR, 190 + PadT + PadB, PadL, 56, PadR, 60);
            g.DrawImage(tapeCream, 42 + 95 - 52, 58 - 22);
            Draw9Slice(g, slices[3], 72 - PadL, 286 - PadT, 236 + PadL + PadR, 155 + PadT + PadB, PadL, 56, PadR, 60);
            g.DrawImage(pinBrass, 72 + 118 - 28, 286 + 8 - 28);

            // Col 2: Todo (STRETCHED to 340px tall!) + WIP (shifted down dynamically)
            Draw9Slice(g, slices[1], 366 - PadL, 38 - PadT, 216 + PadL + PadR, 340 + PadT + PadB, PadL, 56, PadR, 60);
            g.DrawImage(pinWood, 366 + 108 - 28, 38 + 8 - 28);
            Draw9Slice(g, slices[4], 352 - PadL, 412 - PadT, 244 + PadL + PadR, 175 + PadT + PadB, PadL, 56, PadR, 60);
            g.DrawImage(tapeIvory, 352 + 122 - 52, 412 - 22);

            // Col 3: Projects (normal) + Polaroid (STRETCHED chin to 290px tall!)
            Draw9Slice(g, slices[2], 624 - PadL, 58 - PadT, 282 + PadL + PadR, 215 + PadT + PadB, PadL, 76, PadR, 60);
            g.DrawImage(tapeKraft, 624 + 141 - 52, 58 - 22);
            Draw9Slice(g, slices[5], 629 - PadL, 305 - PadT, 272 + PadL + PadR, 290 + PadT + PadB, PadL, 210, PadR, 56);
            g.DrawImage(pinWood, 629 + 136 - 28, 305 + 6 - 28);

            // Labels marking the stretch test
            using (Font f = new Font("Segoe UI", 10f, FontStyle.Bold))
            using (Brush bd = new SolidBrush(Color.FromArgb(68, 58, 50)))
            using (Brush bl = new SolidBrush(Color.FromArgb(250, 246, 238)))
            {
                g.DrawString("CLASS NOTES (normal)", f, bl, 64, 88);
                g.DrawString("TO DO (stretched 340px!)", f, bd, 388, 76);
                g.DrawString("Check middle band for seams", f, bd, 388, 170);
                g.DrawString("PROJECTS (leaf shadow)", f, bd, 650, 92);
                g.DrawString("QUOTE (follows Col 1)", f, bd, 98, 344);
                g.DrawString("WIP (follows Col 2)", f, bl, 380, 460);
                g.DrawString("POLAROID (stretched chin!)", f, bd, 652, 512);
            }
        }
        preview.Save(previewPath, ImageFormat.Png);
        preview.Dispose();

        foreach (Bitmap b in slices) b.Dispose();
        tapeCream.Dispose(); tapeKraft.Dispose(); tapeIvory.Dispose();
        pinWood.Dispose(); pinBrass.Dispose();
    }
}
'@

Add-Type -TypeDefinition $csharp -ReferencedAssemblies System.Drawing
$PreviewPath = Join-Path $PreviewDir 'moodboard_9slice_preview.png'
[MoodboardSliceGen]::GenerateAll($OutDir, $PreviewPath)

# Remove obsolete fixed-size card_*.png files now that 9-slice assets are ready
Get-ChildItem $OutDir -Filter 'card_*.png' -ErrorAction SilentlyContinue | Remove-Item -Force

Get-ChildItem $OutDir -Filter '*.png' | Select-Object Name, Length
Write-Output "Preview saved to: $PreviewPath"
