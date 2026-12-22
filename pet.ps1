# ============================================================
#  豆包桌宠  ·  可自定义造型与台词
#  启动方式：双击「启动桌宠.vbs」
# ============================================================
$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Xaml

$script:BaseDir = $PSScriptRoot
if ([string]::IsNullOrEmpty($script:BaseDir)) {
  $script:BaseDir = Split-Path -Parent $MyInvocation.MyCommand.Definition
}
$script:LogPath = Join-Path $script:BaseDir '运行日志.txt'

function Write-Log([string]$msg) {
  try {
    if ((Test-Path -LiteralPath $script:LogPath) -and ((Get-Item -LiteralPath $script:LogPath).Length -gt 200000)) { Remove-Item -LiteralPath $script:LogPath -Force }
    $line = '[{0}] {1}' -f (Get-Date -Format 'MM-dd HH:mm:ss'), $msg
    Add-Content -LiteralPath $script:LogPath -Value $line -Encoding UTF8
  } catch { }
}

try {
  # ---------------- 单实例 ----------------
  $script:IsNew = $false
  try {
    if ($args.Count -eq 0) {
      $script:Mutex = [System.Threading.Mutex]::new($true, 'DoubaoDesktopPet_v1', [ref]$script:IsNew)
      if (-not $script:IsNew) {
        [System.Windows.MessageBox]::Show('桌宠已经在运行啦～在桌面右下角找找看。', '豆包桌宠') | Out-Null
        exit
      }
    }
  } catch { Write-Log '互斥量创建失败，继续运行' }

  $script:AudioMap = @{}
  $script:Player = $null
  $script:PendingText = ''
  # ---------------- 配置 ----------------
  $script:CfgPath = Join-Path $script:BaseDir '设置.json'
  $script:Cfg = @{
    'X'        = -1
    'Y'        = -1
    '造型'      = '默认小猫'
    '配色'      = '奶油'
    '大小'      = 1.0
    '置顶'      = $true
    '自动说话'   = $true
    '说话间隔'   = 150
    '语音'      = $true
    '键鼠同步'  = $true
    '动作反应'  = $true
    '语音最长'   = 60
    '音量'      = 100
    '音色'      = ''
    '语速'      = 0
  }
  if (Test-Path -LiteralPath $script:CfgPath) {
    try {
      $json = Get-Content -LiteralPath $script:CfgPath -Raw -Encoding UTF8 | ConvertFrom-Json
      foreach ($p in $json.PSObject.Properties) {
        if ($script:Cfg.ContainsKey($p.Name) -and $null -ne $p.Value) { $script:Cfg[$p.Name] = $p.Value }
      }
    } catch { Write-Log "读取设置失败: $_" }
  }

  function Save-Cfg {
    try {
      ($script:Cfg | ConvertTo-Json -Depth 5) | Set-Content -LiteralPath $script:CfgPath -Encoding UTF8
    } catch { Write-Log "保存设置失败: $_" }
  }

  # ---------------- 配色 ----------------
  $script:Palettes = [ordered]@{
    '奶油' = @{ '身体' = '#FFF7EC'; '线' = '#E9D5C0'; '耳' = '#FFCFD9' }
    '樱花' = @{ '身体' = '#FFE3EC'; '线' = '#EFC8D5'; '耳' = '#FFB7CB' }
    '薄荷' = @{ '身体' = '#DCF3E8'; '线' = '#BFE1D3'; '耳' = '#A6E1C9' }
    '天空' = @{ '身体' = '#DEE9FF'; '线' = '#C4D3EF'; '耳' = '#AFC9FF' }
    '焦糖' = @{ '身体' = '#F2D6B8'; '线' = '#DDBA95'; '耳' = '#E5B08D' }
    '紫薯' = @{ '身体' = '#E8DEFF'; '线' = '#D0C1F0'; '耳' = '#C4AEF8' }
  }

  # ---------------- 图片处理（C#，速度快） ----------------
  $script:ImgCode = @'
using System;

public static class DoubaoPetImg
{
    // 从四周向内漫水填充去背景；返回 {移除比例, minX, minY, maxX, maxY}
    static void AddBin(System.Collections.Generic.Dictionary<int, int[]> bins, byte[] px, int i)
    {
        int key = ((px[i + 2] >> 4) << 8) | ((px[i + 1] >> 4) << 4) | (px[i] >> 4);
        int[] v;
        if (!bins.TryGetValue(key, out v)) { v = new int[4]; bins[key] = v; }
        v[0]++;
        v[1] += px[i + 2];
        v[2] += px[i + 1];
        v[3] += px[i];
    }

    static bool IsBg(byte[] px, int i, int[] rr, int[] gg, int[] bb, int tol)
    {
        int r = px[i + 2];
        int g = px[i + 1];
        int b = px[i];
        int best = 9999;
        for (int k = 0; k < rr.Length; k++)
        {
            int d = Math.Abs(r - rr[k]) + Math.Abs(g - gg[k]) + Math.Abs(b - bb[k]);
            if (d < best) { best = d; if (best <= tol) return true; }
        }
        return best <= tol;
    }

    public static double[] CutBackground(byte[] px, int w, int h, int tol)
    {
        int n = w * h;
        var bins = new System.Collections.Generic.Dictionary<int, int[]>();
        for (int x = 0; x < w; x += 2)
        {
            AddBin(bins, px, (0 * w + x) * 4);
            AddBin(bins, px, ((h - 1) * w + x) * 4);
        }
        for (int y = 0; y < h; y += 2)
        {
            AddBin(bins, px, (y * w) * 4);
            AddBin(bins, px, (y * w + w - 1) * 4);
        }
        var list = new System.Collections.Generic.List<int[]>(bins.Values);
        list.Sort(delegate(int[] a, int[] b) { return b[0].CompareTo(a[0]); });
        int rc = Math.Min(8, list.Count);
        if (rc == 0) { return new double[] { 0, 0, 0, -1, -1 }; }
        int[] rr = new int[rc];
        int[] gg = new int[rc];
        int[] bb = new int[rc];
        for (int i = 0; i < rc; i++)
        {
            int[] v = list[i];
            rr[i] = v[1] / v[0];
            gg[i] = v[2] / v[0];
            bb[i] = v[3] / v[0];
        }

        bool[] bg = new bool[n];
        int[] stack = new int[n];
        int sp = 0;
        for (int x = 0; x < w; x++)
        {
            int i0 = x;
            if (!bg[i0] && IsBg(px, i0 * 4, rr, gg, bb, tol)) { bg[i0] = true; stack[sp++] = i0; }
            int i1 = (h - 1) * w + x;
            if (!bg[i1] && IsBg(px, i1 * 4, rr, gg, bb, tol)) { bg[i1] = true; stack[sp++] = i1; }
        }
        for (int y = 0; y < h; y++)
        {
            int j0 = y * w;
            if (!bg[j0] && IsBg(px, j0 * 4, rr, gg, bb, tol)) { bg[j0] = true; stack[sp++] = j0; }
            int j1 = y * w + w - 1;
            if (!bg[j1] && IsBg(px, j1 * 4, rr, gg, bb, tol)) { bg[j1] = true; stack[sp++] = j1; }
        }
        while (sp > 0)
        {
            int p = stack[--sp];
            int x = p % w;
            int y = p / w;
            for (int k = 0; k < 4; k++)
            {
                int nx = x;
                int ny = y;
                if (k == 0) { nx--; }
                else if (k == 1) { nx++; }
                else if (k == 2) { ny--; }
                else { ny++; }
                if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
                int q = ny * w + nx;
                if (bg[q]) continue;
                if (IsBg(px, q * 4, rr, gg, bb, tol)) { bg[q] = true; stack[sp++] = q; }
            }
        }
        int removed = 0;
        for (int i = 0; i < n; i++) { if (bg[i]) removed++; }
        byte[] soft = new byte[n];
        for (int i = 0; i < n; i++)
        {
            if (bg[i]) continue;
            int x = i % w;
            int y = i / w;
            bool edge = false;
            if (x > 0 && bg[i - 1]) edge = true;
            else if (x < w - 1 && bg[i + 1]) edge = true;
            else if (y > 0 && bg[i - w]) edge = true;
            else if (y < h - 1 && bg[i + w]) edge = true;
            if (edge) soft[i] = 1;
        }
        int minX = w, minY = h, maxX = -1, maxY = -1;
        for (int y = 0; y < h; y++)
        {
            for (int x = 0; x < w; x++)
            {
                int i = y * w + x;
                if (bg[i])
                {
                    px[i * 4 + 3] = 0;
                }
                else
                {
                    if (soft[i] == 1) { px[i * 4 + 3] = (byte)(px[i * 4 + 3] * 0.55); }
                    if (x < minX) minX = x;
                    if (x > maxX) maxX = x;
                    if (y < minY) minY = y;
                    if (y > maxY) maxY = y;
                }
            }
        }
        return new double[] { (double)removed / (double)n, minX, minY, maxX, maxY };
    }

    // 找到不透明内容的外框
    public static int[] ContentBox(byte[] px, int w, int h, int alphaMin)
    {
        int minX = w, minY = h, maxX = -1, maxY = -1;
        for (int y = 0; y < h; y++)
        {
            for (int x = 0; x < w; x++)
            {
                if (px[(y * w + x) * 4 + 3] > alphaMin)
                {
                    if (x < minX) minX = x;
                    if (x > maxX) maxX = x;
                    if (y < minY) minY = y;
                    if (y > maxY) maxY = y;
                }
            }
        }
        return new int[] { minX, minY, maxX, maxY };
    }

    public static byte[] Crop(byte[] px, int w, int h, int x0, int y0, int cw, int ch)
    {
        byte[] o = new byte[cw * ch * 4];
        for (int y = 0; y < ch; y++)
        {
            int sy = y0 + y;
            if (sy < 0) sy = 0;
            if (sy > h - 1) sy = h - 1;
            Buffer.BlockCopy(px, (sy * w + x0) * 4, o, y * cw * 4, cw * 4);
        }
        return o;
    }

    // 生成立牌效果：圆形外扩白边 + 透明底
    public static byte[] MakeStandee(byte[] src, int w, int h, int pad, int borderPx)
    {
        int ow = w + pad * 2;
        int oh = h + pad * 2;
        byte[] o = new byte[ow * oh * 4];

        // 距离变换（倒角算法），得到每个像素到不透明区域的距离
        int INF = 999999;
        int[] dist = new int[w * h];
        for (int i = 0; i < w * h; i++) { dist[i] = src[i * 4 + 3] > 60 ? 0 : INF; }
        for (int y = 0; y < h; y++)
        {
            for (int x = 0; x < w; x++)
            {
                int i = y * w + x;
                if (dist[i] == 0) continue;
                int best = dist[i];
                if (x > 0) best = Math.Min(best, dist[i - 1] + 3);
                if (y > 0)
                {
                    best = Math.Min(best, dist[i - w] + 3);
                    if (x > 0) best = Math.Min(best, dist[i - w - 1] + 4);
                    if (x < w - 1) best = Math.Min(best, dist[i - w + 1] + 4);
                }
                dist[i] = best;
            }
        }
        for (int y = h - 1; y >= 0; y--)
        {
            for (int x = w - 1; x >= 0; x--)
            {
                int i = y * w + x;
                if (dist[i] == 0) continue;
                int best = dist[i];
                if (x < w - 1) best = Math.Min(best, dist[i + 1] + 3);
                if (y < h - 1)
                {
                    best = Math.Min(best, dist[i + w] + 3);
                    if (x < w - 1) best = Math.Min(best, dist[i + w + 1] + 4);
                    if (x > 0) best = Math.Min(best, dist[i + w - 1] + 4);
                }
                dist[i] = best;
            }
        }

        int borderD = borderPx * 3;
        for (int y = 0; y < oh; y++)
        {
            for (int x = 0; x < ow; x++)
            {
                int oi = (y * ow + x) * 4;
                int sx = x - pad;
                int sy = y - pad;
                bool inside = (sx >= 0 && sy >= 0 && sx < w && sy < h);
                double whiteA = 0.0;
                double sa = 0.0;
                double sb = 0.0;
                double sg = 0.0;
                double sr = 0.0;
                if (inside)
                {
                    int si = (sy * w + sx) * 4;
                    sa = src[si + 3] / 255.0;
                    sb = src[si];
                    sg = src[si + 1];
                    sr = src[si + 2];
                    double t = (double)(borderD - dist[sy * w + sx]) / 3.6;
                    if (t > 1) t = 1;
                    if (t > 0) whiteA = t * 0.94;
                }
                double oa = sa + whiteA * (1 - sa);
                if (oa <= 0.002) continue;
                double wf = 255.0 * whiteA * (1 - sa);
                double ob = (sb * sa + wf) / oa;
                double og = (sg * sa + wf) / oa;
                double orr = (sr * sa + wf) / oa;
                o[oi] = (byte)Math.Max(0, Math.Min(255, (int)ob));
                o[oi + 1] = (byte)Math.Max(0, Math.Min(255, (int)og));
                o[oi + 2] = (byte)Math.Max(0, Math.Min(255, (int)orr));
                o[oi + 3] = (byte)Math.Max(0, Math.Min(255, (int)(oa * 255)));
            }
        }
        return o;
    }

    // 圆角裁切（带 1.5px 羽化）
    public static void RoundCorners(byte[] px, int w, int h, double ratio)
    {
        double r = Math.Min(w, h) * ratio;
        if (r < 1) r = 1;
        double hw = w / 2.0;
        double hh = h / 2.0;
        for (int y = 0; y < h; y++)
        {
            double py = y + 0.5;
            for (int x = 0; x < w; x++)
            {
                double pxx = x + 0.5;
                double dx = Math.Abs(pxx - hw) - (hw - r);
                double dy = Math.Abs(py - hh) - (hh - r);
                double d;
                if (dx > 0 && dy > 0) { d = Math.Sqrt(dx * dx + dy * dy) - r; }
                else { d = Math.Max(dx, dy) - r; }
                double a = -d;
                if (a >= 1.5) continue;
                double f = a <= 0 ? 0.0 : a / 1.5;
                int i = (y * w + x) * 4 + 3;
                px[i] = (byte)(px[i] * f);
            }
        }
    }
}
'@

  function Ensure-PetImgType {
    if ('DoubaoPetImg' -as [type]) { return }
    Add-Type -TypeDefinition $script:ImgCode -Language CSharp -ErrorAction Stop
  }

  # ---------------- 键鼠输入（C#） ----------------
  $script:InputCode = @'
using System;
public static class PetInput
{
  [System.Runtime.InteropServices.DllImport("user32.dll")]
  static extern short GetAsyncKeyState(int vKey);
  [System.Runtime.InteropServices.DllImport("user32.dll")]
  static extern bool GetCursorPos(out POINT pt);
  public struct POINT { public int X; public int Y; }
  public static bool KeyDown(int vk) { return (GetAsyncKeyState(vk) & 0x8000) != 0; }
  public static int[] MousePos() { POINT pt; GetCursorPos(out pt); return new int[] { pt.X, pt.Y }; }
}
'@

  function Ensure-PetInputType {
    if ('PetInput' -as [type]) { return }
    Add-Type -TypeDefinition $script:InputCode -Language CSharp -ErrorAction Stop
  }

  # ---------------- 造型目录 ----------------
  $script:StylesDir = Join-Path $script:BaseDir '造型'
  if (-not (Test-Path -LiteralPath $script:StylesDir)) { New-Item -ItemType Directory -Path $script:StylesDir -Force | Out-Null }

  # ---------------- 界面 XAML ----------------
  $xamlPet = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Width="170" Height="170"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        Topmost="True" ShowInTaskbar="False" ShowActivated="False"
        ResizeMode="NoResize" WindowStartupLocation="Manual"
        Title="豆包桌宠" UseLayoutRounding="True">
  <Grid x:Name="Root" Background="Transparent">
    <Grid.RenderTransform>
      <TransformGroup>
        <ScaleTransform x:Name="PetScale" ScaleX="1" ScaleY="1" CenterX="85" CenterY="168"/>
        <TranslateTransform x:Name="PetMove" X="0" Y="0"/>
      </TransformGroup>
    </Grid.RenderTransform>

    <Ellipse Width="112" Height="15" Fill="#16000000" HorizontalAlignment="Center" VerticalAlignment="Bottom" Margin="0,0,0,4">
      <Ellipse.Effect>
        <BlurEffect Radius="8"/>
      </Ellipse.Effect>
    </Ellipse>

    <Viewbox x:Name="PetView" Stretch="Uniform" Margin="3,1,3,9">
      <Viewbox.RenderTransform>
        <ScaleTransform x:Name="Breath" ScaleX="1" ScaleY="1"/>
      </Viewbox.RenderTransform>
      <Canvas Width="200" Height="200">
        <Path x:Name="Tail" Data="M 152,182 C 184,188 196,172 190,154" Stroke="#E9D5C0" StrokeThickness="14" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
        <Path x:Name="EarL" Data="M 60,96 C 58,80 59,63 66,53 C 80,61 94,68 104,76 Z" Fill="#FFF7EC" Stroke="#E9D5C0" StrokeThickness="3" StrokeLineJoin="Round"/>
        <Path x:Name="EarR" Data="M 140,96 C 142,80 141,63 134,53 C 120,61 106,68 96,76 Z" Fill="#FFF7EC" Stroke="#E9D5C0" StrokeThickness="3" StrokeLineJoin="Round"/>
        <Path x:Name="EarInL" Data="M 66,88 C 65,77 66,67 70,61 C 79,66 88,71 94,76 Z" Fill="#FFCFD9"/>
        <Path x:Name="EarInR" Data="M 134,88 C 135,77 134,67 130,61 C 121,66 112,71 106,76 Z" Fill="#FFCFD9"/>
        <Ellipse x:Name="Head" Width="128" Height="118" Canvas.Left="36" Canvas.Top="78" Fill="#FFF7EC" Stroke="#E9D5C0" StrokeThickness="3"/>
        <Ellipse Canvas.Left="55" Canvas.Top="130" Width="26" Height="14" Fill="#FFA6B8" Opacity="0.38"/>
        <Ellipse Canvas.Left="119" Canvas.Top="130" Width="26" Height="14" Fill="#FFA6B8" Opacity="0.38"/>
        <Canvas x:Name="EyeLayer">
          <Canvas.RenderTransform>
            <TransformGroup>
              <ScaleTransform x:Name="Blink" ScaleX="1" ScaleY="1" CenterX="100" CenterY="118"/>
              <TranslateTransform x:Name="EyeShift" X="0" Y="0"/>
            </TransformGroup>
          </Canvas.RenderTransform>
          <Ellipse Canvas.Left="73" Canvas.Top="107" Width="17" Height="21" Fill="#463733"/>
          <Ellipse Canvas.Left="110" Canvas.Top="107" Width="17" Height="21" Fill="#463733"/>
          <Ellipse Canvas.Left="77" Canvas.Top="111" Width="6" Height="6" Fill="#FFFFFF"/>
          <Ellipse Canvas.Left="114" Canvas.Top="111" Width="6" Height="6" Fill="#FFFFFF"/>
          <Ellipse Canvas.Left="83" Canvas.Top="120" Width="3" Height="3" Fill="#FFFFFF" Opacity="0.85"/>
          <Ellipse Canvas.Left="120" Canvas.Top="120" Width="3" Height="3" Fill="#FFFFFF" Opacity="0.85"/>
        </Canvas>
        <Path x:Name="Nose" Data="M 95,133 L 105,133 L 100,138.5 Z" Fill="#F2919F"/>
        <Path x:Name="Mouth" Data="M 91,141 C 95.5,148 100,148 100,141.5 C 100,148 104.5,148 109,141" Stroke="#463733" StrokeThickness="2.8" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Fill="Transparent"/>
      </Canvas>
    </Viewbox>

    <Image x:Name="CustomImage" Stretch="Uniform" Margin="3,1,3,9" Visibility="Collapsed"
           RenderOptions.BitmapScalingMode="HighQuality">
      <Image.RenderTransform>
        <TransformGroup>
          <RotateTransform x:Name="ImgTilt" CenterX="85" CenterY="85" Angle="0"/>
          <TranslateTransform x:Name="ImgShift" X="0" Y="0"/>
        </TransformGroup>
      </Image.RenderTransform>
    </Image>

    <Border x:Name="KeyTag" Visibility="Collapsed" HorizontalAlignment="Center" VerticalAlignment="Top" Margin="0,2,0,0"
            Background="#F2747F" CornerRadius="12" Padding="10,5" BorderBrush="#FFFFFF" BorderThickness="1" Opacity="0.95">
      <TextBlock x:Name="KeyTagText" Text="" FontFamily="Microsoft YaHei UI" FontSize="16" FontWeight="Bold"
                 Foreground="White" HorizontalAlignment="Center"/>
    </Border>
  </Grid>
</Window>
'@

  $xamlBub = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        SizeToContent="WidthAndHeight"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        Topmost="True" ShowInTaskbar="False" ShowActivated="False"
        ResizeMode="NoResize" WindowStartupLocation="Manual"
        Title="桌宠台词" UseLayoutRounding="True">
  <Grid Margin="16,0,16,12" Background="Transparent">
    <Grid.RowDefinitions>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="Auto"/>
    </Grid.RowDefinitions>
    <Border Grid.Row="0" Background="#F6FFFFFF" CornerRadius="16" Padding="16,11" HorizontalAlignment="Center" BorderBrush="#22000000" BorderThickness="1">
      <Border.Effect>
        <DropShadowEffect BlurRadius="16" ShadowDepth="3" Direction="270" Opacity="0.16" Color="#000000"/>
      </Border.Effect>
      <TextBlock x:Name="BubbleText" Text="" FontFamily="Microsoft YaHei UI" FontSize="14"
                 Foreground="#3A3A3A" TextWrapping="Wrap" MaxWidth="236" TextAlignment="Center"/>
    </Border>
    <Path Grid.Row="1" Fill="#F6FFFFFF" Data="M 0,0 L 15,0 L 7.5,9 Z" Width="15" Height="9"
          HorizontalAlignment="Center" Margin="0,-1,0,0"/>
  </Grid>
</Window>
'@

  $script:Win = [System.Windows.Markup.XamlReader]::Parse($xamlPet)
  $script:Bub = [System.Windows.Markup.XamlReader]::Parse($xamlBub)
  $script:BubText = $script:Bub.FindName('BubbleText')

  $script:El = @{}
  foreach ($nm in @('PetScale', 'PetMove', 'Breath', 'Blink', 'Head', 'Tail', 'EarL', 'EarR', 'EarInL', 'EarInR', 'Nose', 'Mouth', 'PetView', 'CustomImage', 'EyeShift', 'ImgShift', 'ImgTilt', 'KeyTag', 'KeyTagText', 'Root')) {
    $script:El[$nm] = $script:Win.FindName($nm)
  }

  # ---------------- 状态 ----------------
  $script:Lines = @()
  $script:LastLine = ''
  $script:FrameIndex = 0
  $script:PetState = 'idle'
  $script:StateFrames = @{ idle=@(); typing=@(); mouse=@() }
  $script:PrevKeys = @{}
  $script:PrevMouse = $null
  $script:LastKeyTime = 0
  $script:LastMouseTime = 0
  $script:LastKeyLabel = ''
  $script:Scale = [double]$script:Cfg['大小']
  if ($script:Scale -lt 0.6 -or $script:Scale -gt 1.8) { $script:Scale = 1.0 }

  # ---------------- 大小 / 位置 ----------------
  function Apply-Size {
    $w = [int](170 * $script:Scale)
    $script:Win.Width = $w
    $script:Win.Height = $w
    $ps = $script:El['PetScale']
    $ps.CenterX = $w / 2.0
    $ps.CenterY = $w - 2.0
  }

  function Apply-Position {
    $wa = [System.Windows.SystemParameters]::WorkArea
    $w = $script:Win
    $x = [double]$script:Cfg['X']
    $y = [double]$script:Cfg['Y']
    if ($x -lt 0 -or $y -lt 0) {
      $x = $wa.Right - $w.Width - 50
      $y = $wa.Bottom - $w.Height - 10
    }
    if ($x -lt ($wa.Left - $w.Width + 50)) { $x = $wa.Left + 30 }
    if ($x -gt ($wa.Right - 50)) { $x = $wa.Right - $w.Width - 30 }
    if ($y -lt ($wa.Top - 10)) { $y = $wa.Top + 30 }
    if ($y -gt ($wa.Bottom - 50)) { $y = $wa.Bottom - $w.Height - 20 }
    $w.Left = $x
    $w.Top = $y
  }

  function Position-Bubble {
    if ($script:Bub.Visibility -ne [System.Windows.Visibility]::Visible) { return }
    $w = $script:Win
    $b = $script:Bub
    $bw = $b.ActualWidth
    $bh = $b.ActualHeight
    if ($bw -le 0) { return }
    $x = $w.Left + ($w.Width - $bw) / 2.0
    $y = $w.Top - $bh + 18
    $wa = [System.Windows.SystemParameters]::WorkArea
    if ($x -lt ($wa.Left + 6)) { $x = $wa.Left + 6 }
    if (($x + $bw) -gt ($wa.Right - 6)) { $x = $wa.Right - 6 - $bw }
    if ($y -lt ($wa.Top + 6)) { $y = $w.Top + $w.Height - 16 }
    $b.Left = $x
    $b.Top = $y
  }

  # ---------------- 造型资源 ----------------
  function Load-GifFrames([System.IO.FileInfo]$f) {
    $fr = @()
    try {
      $dec = [System.Windows.Media.Imaging.GifBitmapDecoder]::new([Uri]::new($f.FullName), [System.Windows.Media.Imaging.BitmapCreateOptions]::PreservePixelFormat, [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad)
      foreach ($x in $dec.Frames) { $fr += $x }
    } catch { Write-Log "GIF 读取失败: $_" }
    return $fr
  }

  function Load-ImageFrames([System.IO.FileInfo]$f) {
    $fr = @()
    try {
      $bmp = [System.Windows.Media.Imaging.BitmapImage]::new()
      $bmp.BeginInit()
      $bmp.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
      $bmp.UriSource = [Uri]::new($f.FullName)
      $bmp.EndInit()
      $bmp.Freeze()
      $fr += $bmp
    } catch { Write-Log "图片读取失败 $($f.Name): $_" }
    return $fr
  }

  # 按状态分组：idle（待机）/ typing（打字）/ mouse（握鼠标）
  # 文件名带状态前缀（idle / typing / mouse）的归到对应状态；其余作为通用帧兜底
  function Get-StyleFrames([string]$styleName) {
    $dir = Join-Path $script:StylesDir $styleName
    $result = @{ idle=@(); typing=@(); mouse=@() }
    if (-not (Test-Path -LiteralPath $dir)) { return $result }
    $all = @(Get-ChildItem -LiteralPath $dir -File -Force -ErrorAction SilentlyContinue)

    $generic = @()
    $gif = $all | Where-Object { $_.Extension -ieq '.gif' } | Select-Object -First 1
    if ($gif) { $generic = @(Load-GifFrames $gif) }
    if ($generic.Count -eq 0) {
      $imgs = $all | Where-Object { $_.Extension -imatch '^\.(png|jpg|jpeg|bmp)$' } | Sort-Object Name
      foreach ($f in $imgs) { $generic += @(Load-ImageFrames $f) }
    }

    foreach ($st in @('idle', 'typing', 'mouse')) {
      $g = $all | Where-Object { $_.Extension -ieq '.gif' -and $_.BaseName -like ($st + '*') } | Select-Object -First 1
      if ($g) { $result[$st] = @(Load-GifFrames $g); continue }
      $imgs = $all | Where-Object { $_.Extension -imatch '^\.(png|jpg|jpeg|bmp)$' -and $_.BaseName -like ($st + '*') } | Sort-Object Name
      $fr = @()
      foreach ($f in $imgs) { $fr += @(Load-ImageFrames $f) }
      $result[$st] = $fr
    }
    foreach ($st in @('idle', 'typing', 'mouse')) {
      if ($result[$st].Count -eq 0) { $result[$st] = $generic }
    }
    return $result
  }

  function Get-Period {
    $h = (Get-Date).Hour
    if ($h -ge 5 -and $h -lt 11) { return '早' }
    if ($h -ge 11 -and $h -lt 13) { return '午' }
    if ($h -ge 13 -and $h -lt 18) { return '下午' }
    if ($h -ge 18 -and $h -lt 23) { return '晚' }
    return '深夜'
  }

  function Set-LinePools([string[]]$raw, [string]$audioDir) {
    $generic = @()
    $tagged = @()
    $script:AudioMap = @{}
    foreach ($ln in $raw) {
      $tg = ''
      $tx = $ln
      if ($ln -match '^[\[【]\s*([^\]】]{1,4})\s*[\]】]\s*(.+)$') {
        $tg = $Matches[1].Trim()
        $tx = $Matches[2].Trim()
      }
      if ($tx -match '^(.+?)\s*\|\s*([^|]+\.(?:wav|mp3|wma|m4a|WAV|MP3|WMA|M4A))\s*$') {
        $cand = $Matches[2].Trim()
        $path = Join-Path $audioDir $cand
        if (Test-Path -LiteralPath $path) {
          $tx = $Matches[1].Trim()
          $script:AudioMap[$tx] = $path
        }
      }
      if ($tx -eq '') { continue }
      if ($tg -ne '') {
        $tagged += [pscustomobject]@{ 'T' = $tg; 'X' = $tx }
      } else {
        $generic += $tx
      }
    }
    $script:LinesGeneric = $generic
    $script:LinesTagged = $tagged
    $all = @()
    $all += $generic
    foreach ($it in $tagged) { $all += $it.X }
    $script:Lines = $all
    if ($script:AudioMap.Count -gt 0) { Write-Log ("台词配对音频 {0} 条" -f $script:AudioMap.Count) }
    Update-NowLines
  }

  function Update-NowLines {
    $per = Get-Period
    $now = @()
    if ($script:LinesTagged) {
      foreach ($it in $script:LinesTagged) {
        if ($it.T -eq $per -or $it.T -eq '全天' -or $it.T -eq '现在') { $now += $it.X }
      }
    }
    $script:LinesNow = $now
  }

  function Load-Lines([string]$styleName) {
    $out = @()
    $p = Join-Path (Join-Path $script:StylesDir $styleName) '台词.txt'
    if (Test-Path -LiteralPath $p) {
      try {
        $out = @(Get-Content -LiteralPath $p -Encoding UTF8 | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' -and -not $_.StartsWith('#') })
      } catch { Write-Log "台词读取失败: $_" }
    }
    if ($out.Count -eq 0 -and $styleName -ne '默认小猫') {
      $p2 = Join-Path (Join-Path $script:StylesDir '默认小猫') '台词.txt'
      if (Test-Path -LiteralPath $p2) {
        try {
          $out = @(Get-Content -LiteralPath $p2 -Encoding UTF8 | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' -and -not $_.StartsWith('#') })
        } catch { }
      }
    }
    $audioDir = Join-Path (Join-Path $script:StylesDir $styleName) '语音'
    Set-LinePools $out $audioDir
  }

  function Apply-Palette([string]$name) {
    $p = $script:Palettes[$name]
    if (-not $p) { $p = $script:Palettes['奶油']; $name = '奶油' }
    $body = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.ColorConverter]::ConvertFromString($p['身体']))
    $line = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.ColorConverter]::ConvertFromString($p['线']))
    $ear = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.ColorConverter]::ConvertFromString($p['耳']))
    $script:El['Head'].Fill = $body
    $script:El['Head'].Stroke = $line
    $script:El['EarL'].Fill = $body
    $script:El['EarL'].Stroke = $line
    $script:El['EarR'].Fill = $body
    $script:El['EarR'].Stroke = $line
    $script:El['EarInL'].Fill = $ear
    $script:El['EarInR'].Fill = $ear
    $script:El['Tail'].Stroke = $line
    $script:Cfg['配色'] = $name
  }

  function Get-StylePalette([string]$styleName) {
    $f = Join-Path (Join-Path $script:StylesDir $styleName) '颜色.txt'
    if (Test-Path -LiteralPath $f) {
      try {
        $v = (Get-Content -LiteralPath $f -Encoding UTF8 -TotalCount 1)
        if ($v -and $v.Trim() -ne '') { return $v.Trim() }
      } catch { }
    }
    return [string]$script:Cfg['配色']
  }

  function Get-CurStateFrames {
    $fr = $script:StateFrames[$script:PetState]
    if (-not $fr -or $fr.Count -eq 0) { $fr = $script:StateFrames['idle'] }
    return $fr
  }

  function Show-StateFrame {
    $fr = Get-CurStateFrames
    if ($fr.Count -gt 0) {
      $script:FrameIndex = 0
      $script:El['CustomImage'].Source = $fr[0]
    }
  }

  function Apply-Style([string]$styleName) {
    $frames = Get-StyleFrames $styleName
    Load-Lines $styleName
    $script:StateFrames = $frames
    $anyCustom = $false
    foreach ($st in @('idle', 'typing', 'mouse')) { if ($frames[$st].Count -gt 0) { $anyCustom = $true } }
    if ($anyCustom) {
      $script:El['PetView'].Visibility = [System.Windows.Visibility]::Collapsed
      $script:El['CustomImage'].Visibility = [System.Windows.Visibility]::Visible
      Show-StateFrame
      $fr = Get-CurStateFrames
      if ($fr.Count -gt 1) { $script:FrameTimer.Start() } else { $script:FrameTimer.Stop() }
    } else {
      $script:StateFrames = @{ idle=@(); typing=@(); mouse=@() }
      $script:El['CustomImage'].Visibility = [System.Windows.Visibility]::Collapsed
      $script:El['PetView'].Visibility = [System.Windows.Visibility]::Visible
      $script:FrameTimer.Stop()
      Apply-Palette (Get-StylePalette $styleName)
    }
  }

  # ---------------- 上传照片做造型 ----------------
  function New-PhotoStyle([string]$src, [string]$mode) {
    Ensure-PetImgType

    $bmp = [System.Windows.Media.Imaging.BitmapImage]::new()
    $bmp.BeginInit()
    $bmp.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
    $bmp.UriSource = [Uri]::new($src)
    $bmp.EndInit()
    $bmp.Freeze()

    $maxSide = 760
    $long = [math]::Max($bmp.PixelWidth, $bmp.PixelHeight)
    if ($long -le 0) { throw '这张图片读不出来' }
    $srcBitmap = $bmp
    if ($long -gt $maxSide) {
      $sc = $maxSide / [double]$long
      $srcBitmap = [System.Windows.Media.Imaging.TransformedBitmap]::new($bmp, [System.Windows.Media.ScaleTransform]::new($sc, $sc))
    }
    $conv = [System.Windows.Media.Imaging.FormatConvertedBitmap]::new($srcBitmap, [System.Windows.Media.PixelFormats]::Bgra32, $null, 0)
    $w = $conv.PixelWidth
    $h = $conv.PixelHeight
    if ($w -lt 16 -or $h -lt 16) { throw '这张图片太小啦' }
    $stride = $w * 4
    $bytes = New-Object 'byte[]' ($stride * $h)
    $conv.CopyPixels($bytes, $stride, 0)

    # 判断是不是已经有透明背景的图
    $edgeA = 0
    $edgeN = 0
    for ($x = 0; $x -lt $w; $x += 3) {
      $edgeN += 2
      if ($bytes[$x * 4 + 3] -lt 24) { $edgeA++ }
      $t1 = ((($h - 1) * $w) + $x) * 4 + 3
      if ($bytes[$t1] -lt 24) { $edgeA++ }
    }
    for ($y = 0; $y -lt $h; $y += 3) {
      $edgeN += 2
      $t2 = ($y * $w) * 4 + 3
      if ($bytes[$t2] -lt 24) { $edgeA++ }
      $t3 = (($y * $w) + $w - 1) * 4 + 3
      if ($bytes[$t3] -lt 24) { $edgeA++ }
    }
    $hasAlpha = ($edgeN -gt 0 -and ($edgeA / [double]$edgeN) -gt 0.3)

    $outBytes = $bytes
    $ow = $w
    $oh = $h
    $note = ''

    if ($mode -eq 'cut' -or $mode -eq 'sign') {
      $cutOk = $false
      if ($hasAlpha) {
        $box = [DoubaoPetImg]::ContentBox($outBytes, $ow, $oh, 12)
        if ($box[2] -gt $box[0] -and $box[3] -gt $box[1]) {
          $pad = [int]([math]::Max(2, [math]::Min($ow, $oh) * 0.01))
          $x0 = [math]::Max(0, $box[0] - $pad)
          $y0 = [math]::Max(0, $box[1] - $pad)
          $x1 = [math]::Min($ow - 1, $box[2] + $pad)
          $y1 = [math]::Min($oh - 1, $box[3] + $pad)
          $cw = [int]($x1 - $x0 + 1)
          $ch = [int]($y1 - $y0 + 1)
          $outBytes = [DoubaoPetImg]::Crop($outBytes, $ow, $oh, [int]$x0, [int]$y0, $cw, $ch)
          $ow = $cw
          $oh = $ch
        }
        $cutOk = $true
        $note = '这张本来就是透明背景，直接用上啦'
      } else {
        $res = [DoubaoPetImg]::CutBackground($outBytes, $ow, $oh, 68)
        if ($res[0] -gt 0.02 -and $res[0] -lt 0.92 -and $res[3] -gt $res[1] -and $res[4] -gt $res[2]) {
          $pad = [int]([math]::Max(3, [math]::Min($ow, $oh) * 0.02))
          $x0 = [math]::Max(0, [int]$res[1] - $pad)
          $y0 = [math]::Max(0, [int]$res[2] - $pad)
          $x1 = [math]::Min($ow - 1, [int]$res[3] + $pad)
          $y1 = [math]::Min($oh - 1, [int]$res[4] + $pad)
          $cw = [int]($x1 - $x0 + 1)
          $ch = [int]($y1 - $y0 + 1)
          $outBytes = [DoubaoPetImg]::Crop($outBytes, $ow, $oh, [int]$x0, [int]$y0, $cw, $ch)
          $ow = $cw
          $oh = $ch
          $cutOk = $true
          $note = '背景已经帮你去掉啦'
        } else {
          [DoubaoPetImg]::RoundCorners($outBytes, $ow, $oh, 0.18)
          $note = '这张背景有点复杂，我先做成圆角照片啦'
        }
      }
      if ($mode -eq 'sign' -and $cutOk) {
        $padS = [int]([math]::Max(5, [math]::Min($ow, $oh) * 0.022))
        $bdS = [int]([math]::Max(3, [math]::Min($ow, $oh) * 0.014))
        $nb = [DoubaoPetImg]::MakeStandee($outBytes, $ow, $oh, $padS, $bdS)
        $ow = $ow + 2 * $padS
        $oh = $oh + 2 * $padS
        $outBytes = $nb
        $note = '做成透明立牌啦（带白边）'
      }
    } else {
      [DoubaoPetImg]::RoundCorners($outBytes, $ow, $oh, 0.18)
      $note = '做成圆角照片啦'
    }

    $i = 1
    while (Test-Path -LiteralPath (Join-Path $script:StylesDir ("照片造型{0}" -f $i))) { $i++ }
    $name = "照片造型{0}" -f $i
    $dir = Join-Path $script:StylesDir $name
    New-Item -ItemType Directory -Path $dir -Force | Out-Null

    $outPath = Join-Path $dir '1.png'
    $wb = [System.Windows.Media.Imaging.WriteableBitmap]::new($ow, $oh, 96, 96, [System.Windows.Media.PixelFormats]::Bgra32, $null)
    $wb.WritePixels([System.Windows.Int32Rect]::new(0, 0, $ow, $oh), $outBytes, $ow * 4, 0)
    $enc = [System.Windows.Media.Imaging.PngBitmapEncoder]::new()
    $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($wb))
    $fs = [System.IO.File]::Open($outPath, [System.IO.FileMode]::Create)
    try { $enc.Save($fs) } finally { $fs.Close() }

    $defLines = Join-Path (Join-Path $script:StylesDir '默认小猫') '台词.txt'
    if (Test-Path -LiteralPath $defLines) {
      Copy-Item -LiteralPath $defLines -Destination (Join-Path $dir '台词.txt') -Force
    }
    $script:LastNote = $note
    return $name
  }

  function Start-PhotoJob([string]$path, [string]$mode) {
    $script:PendingPhoto = @{ 'Path' = $path; 'Mode' = $mode }
    Show-Bubble '照片收到，正在加工…'
    $script:PhotoTimer.Stop()
    $script:PhotoTimer.Start()
  }

  function Show-PhotoModeMenu([string]$path) {
    $script:PendingPath = $path
    $m = New-Object System.Windows.Controls.ContextMenu
    $m.FontFamily = 'Microsoft YaHei UI'
    $m.FontSize = 13
    $hd = New-Object System.Windows.Controls.MenuItem
    $hd.Header = '这张照片想怎么用？'
    $hd.IsEnabled = $false
    $m.Items.Add($hd) | Out-Null
    $m.Items.Add((New-Object System.Windows.Controls.Separator)) | Out-Null
    foreach ($o in @(@('cut', '自动去掉背景（推荐，纯色背景效果最好）'), @('sign', '做成透明立牌（白边抠图，像摆件）'), @('keep', '整张照片直接用（做成圆角照片）'))) {
      $it = New-Object System.Windows.Controls.MenuItem
      $it.Header = $o[1]
      $it.Tag = $o[0]
      $it.Add_Click({
        param($s, $e)
        Start-PhotoJob ([string]$script:PendingPath) ([string]$s.Tag)
      })
      $m.Items.Add($it) | Out-Null
    }
    $script:Menu = $m
    $m.PlacementTarget = $script:Win
    $m.Placement = [System.Windows.Controls.Primitives.PlacementMode]::MousePoint
    $m.IsOpen = $true
  }

  function Invoke-PhotoPicker {
    $dlg = New-Object Microsoft.Win32.OpenFileDialog
    $dlg.Title = '选一张照片，做我的新造型'
    $dlg.Filter = '图片文件|*.png;*.jpg;*.jpeg;*.bmp;*.gif|所有文件|*.*'
    $ok = $dlg.ShowDialog()
    if ($ok -eq $true) { Show-PhotoModeMenu $dlg.FileName }
  }

  # ---------------- 动画 ----------------
  function Invoke-Hop {
    if (-not [bool]$script:Cfg['动作反应']) { return }
    $t = $script:El['PetMove']
    $a = [System.Windows.Media.Animation.DoubleAnimation]::new(0.0, -15.0, [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(130)))
    $a.AutoReverse = $true
    $ease = [System.Windows.Media.Animation.SineEase]::new()
    $ease.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseOut
    $a.EasingFunction = $ease
    $t.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $a)
  }

  function Invoke-Squash {
    if (-not [bool]$script:Cfg['动作反应']) { return }
    $s = $script:El['PetScale']
    $a = [System.Windows.Media.Animation.DoubleAnimation]::new(1.0, 1.07, [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(110)))
    $a.AutoReverse = $true
    $s.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $a)
    $b = [System.Windows.Media.Animation.DoubleAnimation]::new(1.0, 0.94, [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(110)))
    $b.AutoReverse = $true
    $s.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $b)
  }

  # 按键编号 → 显示用的字母/键名
  function Get-KeyLabel([int]$vk) {
    if ($vk -ge 0x41 -and $vk -le 0x5A) { return [char]($vk) }
    if ($vk -ge 0x30 -and $vk -le 0x39) { return [char]($vk) }
    if ($vk -ge 0x60 -and $vk -le 0x69) { return [char]($vk - 0x60) }
    switch ($vk) {
      0x20 { return '空格' }
      0x0D { return '回车' }
      0x10 { return 'Shift' }
      0xA0 { return 'Shift' }
      0xA1 { return 'Shift' }
      0x11 { return 'Ctrl' }
      0xA2 { return 'Ctrl' }
      0xA3 { return 'Ctrl' }
      0x12 { return 'Alt' }
      0xA4 { return 'Alt' }
      0xA5 { return 'Alt' }
      0x1B { return 'Esc' }
      0x09 { return 'Tab' }
      0x14 { return 'Caps' }
      0x08 { return '退格' }
      0x25 { return '←' }
      0x26 { return '↑' }
      0x27 { return '→' }
      0x28 { return '↓' }
      0x6A { return '*' }
      0x6B { return '+' }
      0x6C { return '-' }
      0x6D { return '.' }
      0x6E { return '/' }
      0xBA { return ';' }
      0xBB { return '=' }
      0xBC { return ',' }
      0xBD { return '-' }
      0xBE { return '.' }
      0xBF { return '/' }
      0xC0 { return '`' }
      0xDB { return '[' }
      0xDC { return '\' }
      0xDD { return ']' }
      0xDE { return "'" }
    }
    if ($vk -ge 0x70 -and $vk -le 0x7B) { return 'F' + ($vk - 0x6F) }
    return '#' + $vk
  }

  function Show-KeyTag([string]$label) {
    if ([string]::IsNullOrEmpty($label)) { return }
    $script:El['KeyTagText'].Text = $label
    $script:El['KeyTag'].Visibility = [System.Windows.Visibility]::Visible
    $script:KeyTagTimer.Stop()
    $script:KeyTagTimer.Interval = [TimeSpan]::FromMilliseconds(700)
    $script:KeyTagTimer.Start()
  }

  # 眼睛/身体跟随鼠标方向
  function Update-Look([int]$cx, [int]$cy) {
    $w = $script:Win
    $centerX = $w.Left + $w.Width / 2.0
    $centerY = $w.Top + $w.Height / 2.0
    $dx = $cx - $centerX
    $dy = $cy - $centerY
    $nx = $dx / 300.0
    $ny = $dy / 300.0
    if ($nx -lt -1) { $nx = -1 } elseif ($nx -gt 1) { $nx = 1 }
    if ($ny -lt -1) { $ny = -1 } elseif ($ny -gt 1) { $ny = 1 }
    $eye = $script:El['EyeShift']
    if ($eye) { $eye.X = $nx * 5.0; $eye.Y = $ny * 3.0 }
    $imgShift = $script:El['ImgShift']
    if ($imgShift) { $imgShift.X = $nx * 4.0; $imgShift.Y = $ny * 3.0 }
    $imgTilt = $script:El['ImgTilt']
    if ($imgTilt) { $imgTilt.Angle = $nx * 6.0 }
  }

  function Reset-Look {
    $eye = $script:El['EyeShift']
    if ($eye) { $eye.X = 0; $eye.Y = 0 }
    $imgShift = $script:El['ImgShift']
    if ($imgShift) { $imgShift.X = 0; $imgShift.Y = 0 }
    $imgTilt = $script:El['ImgTilt']
    if ($imgTilt) { $imgTilt.Angle = 0 }
  }

  # ---------------- 键鼠同步状态 ----------------
  function Set-PetState([string]$st) {
    if ($st -eq $script:PetState) { return }
    $script:PetState = $st
    $hasCustom = $false
    foreach ($s in @('idle', 'typing', 'mouse')) { if ($script:StateFrames[$s].Count -gt 0) { $hasCustom = $true } }
    if ($hasCustom) {
      Show-StateFrame
      $fr = Get-CurStateFrames
      if ($fr.Count -gt 1) { $script:FrameTimer.Start() } else { $script:FrameTimer.Stop() }
    }
    # 进入新状态时给个小反应（内置猫和照片造型都生效）
    if ($st -eq 'typing') { Invoke-Squash }
    elseif ($st -eq 'mouse') { Invoke-Hop }
  }

  # ---------------- 自己的音频当语音 ----------------
  function Get-CurVoiceDir {
    $d = Join-Path (Join-Path $script:StylesDir ([string]$script:Cfg['造型'])) '语音'
    if (-not (Test-Path -LiteralPath $d)) { $null = New-Item -ItemType Directory -Path $d -Force }
    return $d
  }

  function Add-AudioFiles([string[]]$paths) {
    $good = @()
    foreach ($f in $paths) {
      if ($f -imatch '\.(wav|mp3|wma|m4a|mp4|m4v|mov|wmv|avi)$' -and (Test-Path -LiteralPath $f)) { $good += $f }
    }
    if ($good.Count -eq 0) { Show-Bubble '我只收 mp3/wav 声音或 mp4/mov 视频哦'; return }
    $dir = Get-CurVoiceDir
    $n = 0
    foreach ($f in $good) {
      try {
        $name = [System.IO.Path]::GetFileName($f)
        $dst = Join-Path $dir $name
        $k = 1
        while (Test-Path -LiteralPath $dst) {
          $bn = [System.IO.Path]::GetFileNameWithoutExtension($name)
          $ex = [System.IO.Path]::GetExtension($name)
          $dst = Join-Path $dir ('{0}_{1}{2}' -f $bn, $k, $ex)
          $k++
        }
        Copy-Item -LiteralPath $f -Destination $dst -Force
        $n++
      } catch { Write-Log "复制音频失败: $_" }
    }
    if ($n -gt 0) {
      $script:Cfg['语音'] = $true
      Save-Cfg
      Load-Lines ([string]$script:Cfg['造型'])
      $clips = @(Get-AudioClips ([string]$script:Cfg['造型']))
      if ($clips.Count -gt 0) { $null = Play-Audio $clips[(Get-Random -Minimum 0 -Maximum $clips.Count)] }
      $vid = @($good | Where-Object { $_ -imatch '\.(mp4|m4v|mov|wmv|avi)$' }).Count
      if ($vid -gt 0) { Show-Bubble ('收到 {0} 段声音（其中 {1} 个是视频，用视频里的音轨说话）' -f $n, $vid) }
      else { Show-Bubble ('收到 {0} 段声音，以后说话就用它们啦' -f $n) }
    }
  }

  function Invoke-AudioPicker {
    try {
      $dlg = New-Object Microsoft.Win32.OpenFileDialog
      $dlg.Title = '选几段声音或视频当语音'
      $dlg.Filter = '声音和视频|*.wav;*.mp3;*.wma;*.m4a;*.mp4;*.m4v;*.mov;*.wmv;*.avi|声音文件|*.wav;*.mp3;*.wma;*.m4a|视频文件|*.mp4;*.m4v;*.mov;*.wmv;*.avi|所有文件|*.*'
      $dlg.Multiselect = $true
      if ($dlg.ShowDialog() -eq $true) { Add-AudioFiles @($dlg.FileNames) }
    } catch { Write-Log "选择音频失败: $_" }
  }

  # ---------------- 语音朗读 ----------------
  function Get-VoiceNames {
    if ($script:VoiceLoaded) { return $script:VoiceNames }
    $names = @()
    try {
      Add-Type -AssemblyName System.Speech
      $vs = New-Object System.Speech.Synthesis.SpeechSynthesizer
      foreach ($v in $vs.GetInstalledVoices()) {
        if ($v.Enabled) { $names += $v.VoiceInfo.Name }
      }
      $vs.Dispose()
    } catch {
      Write-Log "读取语音列表失败: $_"
    }
    $script:VoiceNames = $names
    $script:VoiceLoaded = $true
    return $names
  }

  function Get-Synth {
    if ($script:Synth) { return $script:Synth }
    try {
      Add-Type -AssemblyName System.Speech
      $s = New-Object System.Speech.Synthesis.SpeechSynthesizer
      $voices = @()
      foreach ($v in $s.GetInstalledVoices()) {
        if ($v.Enabled) { $voices += $v }
      }
      if ($voices.Count -eq 0) {
        $s.Dispose()
        $script:Synth = $null
        return $null
      }
      $want = [string]$script:Cfg['音色']
      $pick = $null
      if ($want -ne '') {
        foreach ($v in $voices) { if ($v.VoiceInfo.Name -eq $want) { $pick = $v; break } }
      }
      if (-not $pick) {
        foreach ($v in $voices) { if ($v.VoiceInfo.Culture.Name -like 'zh*') { $pick = $v; break } }
      }
      if (-not $pick) { $pick = $voices[0] }
      try { $s.SelectVoice($pick.VoiceInfo.Name) } catch { Write-Log "选择语音失败: $_" }
      try { $s.Volume = [int]$script:Cfg['音量'] } catch { $s.Volume = 100 }
      $rate = [int]$script:Cfg['语速']
      if ($rate -lt -6) { $rate = -6 }
      if ($rate -gt 6) { $rate = 6 }
      $s.Rate = $rate
      $script:Synth = $s
      $script:Cfg['音色'] = $pick.VoiceInfo.Name
    } catch {
      Write-Log "语音初始化失败: $_"
      $script:Synth = $null
    }
    return $script:Synth
  }

  function Get-AudioClips([string]$styleName) {
    $dir = Join-Path (Join-Path $script:StylesDir $styleName) '语音'
    if (-not (Test-Path -LiteralPath $dir)) { return @() }
    $list = @()
    try {
      $list = @(Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -imatch '^\.(wav|mp3|wma|m4a|mp4|m4v|mov|wmv|avi)$' } | Sort-Object Name | ForEach-Object { $_.FullName })
    } catch { }
    return $list
  }

  function Play-Audio([string]$path) {
    try {
      if ($script:Synth) { try { $script:Synth.SpeakAsyncCancelAll() } catch { } }
      if (-not $script:Player) {
        $script:Player = New-Object System.Windows.Media.MediaPlayer
        $script:Player.Volume = 1.0
        Apply-Volume
        $script:Player.Add_MediaFailed({
          param($s, $e)
          Write-Log "音频解码失败: $($e.ErrorException.Message)"
          if ($script:PendingText) { try { Speak-Tts $script:PendingText } catch { } }
          if ($script:Bub.IsVisible) { $script:BubbleTimer.Stop(); $script:BubbleTimer.Start() }
        })
        $script:Player.Add_MediaOpened({
          try {
            $d = $script:Player.NaturalDuration.TimeSpan.TotalSeconds
            if ($d -gt 0 -and $script:Bub.IsVisible) {
              $ms = [int][math]::Min(20000, [math]::Max(2200, $d * 1000))
              $script:BubbleTimer.Stop()
              $script:BubbleTimer.Interval = [TimeSpan]::FromMilliseconds($ms)
              $script:BubbleTimer.Start()
            }
          } catch { }
        })
      }
      $script:Player.Stop()
      $script:Player.Open([Uri]::new($path))
      $script:Player.Play()
      # 语音最长秒数：默认 60 秒，0 = 有多长放多长
      $cap = 60
      try { $cap = [int]$script:Cfg['语音最长'] } catch { }
      $script:VoiceCapTimer.Stop()
      if ($cap -gt 0) {
        $script:VoiceCapTimer.Interval = [TimeSpan]::FromSeconds($cap)
        $script:VoiceCapTimer.Start()
      }
      Write-Log "播放音频: $path"
      return $true
    } catch {
      Write-Log "播放音频失败: $_"
      return $false
    }
  }

  function Speak-Tts([string]$t) {
    $s = Get-Synth
    if (-not $s) { return }
    $clean = $t -replace '[~～→…\*]', '，'
    $s.SpeakAsyncCancelAll()
    $s.SpeakAsync($clean) | Out-Null
  }

  function Speak-Text([string]$t) {
    if (-not [bool]$script:Cfg['语音']) { return }
    if ([string]::IsNullOrWhiteSpace($t)) { return }
    $script:PendingText = $t
    try {
      # 1) 这句台词配了自己的音频/视频
      if ($script:AudioMap -and $script:AudioMap.ContainsKey($t)) {
        $pair = [string]$script:AudioMap[$t]
        if ((Test-Path -LiteralPath $pair) -and (Play-Audio $pair)) { return }
      }
      # 2) 造型自带语音文件夹，随机放一段
      $clips = @(Get-AudioClips ([string]$script:Cfg['造型']))
      if ($clips.Count -gt 0) {
        $pick = $clips[(Get-Random -Minimum 0 -Maximum $clips.Count)]
        if (Play-Audio $pick) { return }
      }
      # 3) 都没有就用系统朗读
      Speak-Tts $t
    } catch {
      Write-Log "朗读失败: $_"
    }
  }
  # ---------------- 音量 / 静音 ----------------
  function Apply-Volume {
    $v = 100
    try { $v = [int]$script:Cfg['音量'] } catch { }
    if ($v -lt 0) { $v = 0 }
    if ($v -gt 100) { $v = 100 }
    if ($script:Player) { try { $script:Player.Volume = ($v / 100.0) } catch { } }
    if ($script:Synth) { try { $script:Synth.Volume = $v } catch { } }
  }

  function Set-Mute([bool]$off) {
    $script:Cfg['语音'] = (-not $off)
    Save-Cfg
    Apply-Volume
    if ($off) {
      if ($script:Player) { try { $script:Player.Stop() } catch { } }
      if ($script:Synth) { try { $script:Synth.SpeakAsyncCancelAll() } catch { } }
      Show-Bubble '声音关掉啦（Ctrl+点我 可以再打开）'
    } else {
      Show-Bubble '声音打开啦'
      Speak-Text '声音恢复啦'
    }
  }

  # ---------------- 说话 ----------------
  function Show-Bubble([string]$text) {
    $b = $script:Bub
    $b.Opacity = 0
    $script:BubText.Text = $text
    $b.Show()
    $b.UpdateLayout()
    Position-Bubble
    $b.Opacity = 1
    $ms = [math]::Min(9000, [math]::Max(3200, 1500 + $text.Length * 130))
    $script:BubbleTimer.Stop()
    $script:BubbleTimer.Interval = [TimeSpan]::FromMilliseconds($ms)
    $script:BubbleTimer.Start()
  }

  function Say-Line {
    if (-not $script:Lines -or $script:Lines.Count -eq 0) { Load-Lines ([string]$script:Cfg['造型']) }
    if (-not $script:Lines -or $script:Lines.Count -eq 0) { Show-Bubble '右键我 → 编辑台词，把想说的话写进去吧'; return }
    Update-NowLines
    $pool = $script:Lines
    if ($script:LinesNow -and $script:LinesNow.Count -gt 0) {
      $useNow = $true
      if ($script:LinesGeneric -and $script:LinesGeneric.Count -gt 0) {
        $useNow = ((Get-Random -Minimum 0 -Maximum 100) -lt 62)
      }
      if ($useNow) { $pool = $script:LinesNow }
    }
    $n = $pool.Count
    $t = $pool[(Get-Random -Minimum 0 -Maximum $n)]
    $guard = 0
    while ($t -eq $script:LastLine -and $n -gt 1 -and $guard -lt 10) {
      $t = $pool[(Get-Random -Minimum 0 -Maximum $n)]
      $guard++
    }
    $script:LastLine = $t
    Show-Bubble $t
    Speak-Text $t
    Invoke-Hop
    Invoke-Squash
  }

  # ---------------- 计时器 ----------------
  $script:BubbleTimer = New-Object System.Windows.Threading.DispatcherTimer
  $script:BubbleTimer.Add_Tick({ $script:BubbleTimer.Stop(); $script:Bub.Hide() })

  $script:VoiceCapTimer = New-Object System.Windows.Threading.DispatcherTimer
  $script:VoiceCapTimer.Add_Tick({
    $script:VoiceCapTimer.Stop()
    if ($script:Player) { try { $script:Player.Stop() } catch { } }
  })

  $script:FrameTimer = New-Object System.Windows.Threading.DispatcherTimer
  $script:FrameTimer.Interval = [TimeSpan]::FromMilliseconds(110)
  $script:FrameTimer.Add_Tick({
    $fr = Get-CurStateFrames
    if ($fr.Count -gt 1) {
      $script:FrameIndex = ($script:FrameIndex + 1) % $fr.Count
      $script:El['CustomImage'].Source = $fr[$script:FrameIndex]
    }
  })

  $script:BlinkTimer = New-Object System.Windows.Threading.DispatcherTimer
  $script:BlinkTimer.Interval = [TimeSpan]::FromSeconds(4)
  $script:BlinkTimer.Add_Tick({
    $script:BlinkTimer.Interval = [TimeSpan]::FromSeconds((Get-Random -Minimum 25 -Maximum 65) / 10.0)
    if ($script:El['PetView'].Visibility -ne [System.Windows.Visibility]::Visible) { return }
    $a = [System.Windows.Media.Animation.DoubleAnimation]::new(1.0, 0.05, [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(70)))
    $a.AutoReverse = $true
    $script:El['Blink'].BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $a)
  })

  $script:IdleTimer = New-Object System.Windows.Threading.DispatcherTimer
  $script:IdleTimer.Add_Tick({
    $iv = [double]$script:Cfg['说话间隔']
    if ($iv -lt 20) { $iv = 150 }
    $script:IdleTimer.Interval = [TimeSpan]::FromSeconds($iv)
    if ([bool]$script:Cfg['自动说话'] -and $script:Bub.Visibility -ne [System.Windows.Visibility]::Visible) { Say-Line }
  })

  $script:GreetTimer = New-Object System.Windows.Threading.DispatcherTimer
  $script:GreetTimer.Interval = [TimeSpan]::FromMilliseconds(900)
  $script:GreetTimer.Add_Tick({ $script:GreetTimer.Stop(); Say-Line })

  $script:PhotoTimer = New-Object System.Windows.Threading.DispatcherTimer
  $script:PhotoTimer.Interval = [TimeSpan]::FromMilliseconds(160)
  $script:PhotoTimer.Add_Tick({
    $script:PhotoTimer.Stop()
    $job = $script:PendingPhoto
    if (-not $job) { return }
    try {
      $nm = New-PhotoStyle $job['Path'] $job['Mode']
      $script:PendingPhoto = $null
      $script:Cfg['造型'] = $nm
      Save-Cfg
      Apply-Style $nm
      $note = [string]$script:LastNote
      if ([string]::IsNullOrEmpty($note)) { $note = '换好啦' }
      Show-Bubble $note
      Invoke-Hop
      Invoke-Squash
    } catch {
      $script:PendingPhoto = $null
      Write-Log "照片处理失败: $_"
      Show-Bubble '这张照片没处理成功，换一张试试？'
    }
  })

  # ---------------- 键鼠活动检测计时器 ----------------
  $script:StateTimer = New-Object System.Windows.Threading.DispatcherTimer
  $script:StateTimer.Interval = [TimeSpan]::FromMilliseconds(120)
  $script:StateTimer.Add_Tick({
    if (-not [bool]$script:Cfg['键鼠同步']) { return }
    try {
      Ensure-PetInputType
      $now = [Environment]::TickCount
      $pos = [PetInput]::MousePos()
      if ($null -ne $script:PrevMouse) {
        if ([math]::Abs($pos[0] - $script:PrevMouse[0]) + [math]::Abs($pos[1] - $script:PrevMouse[1]) -gt 3) { $script:LastMouseTime = $now }
      }
      $script:PrevMouse = $pos
      $pressed = $false
      $clicked = $false
      for ($vk = 1; $vk -le 254; $vk++) {
        $down = [PetInput]::KeyDown($vk)
        if ($down) {
          if (-not $script:PrevKeys.ContainsKey($vk)) {
            if ($vk -le 7) { $clicked = $true }
            else { $pressed = $true; $script:LastKeyLabel = (Get-KeyLabel $vk) }
          }
          $script:PrevKeys[$vk] = $true
        } else {
          $script:PrevKeys.Remove($vk)
        }
      }
      if ($pressed) {
        $script:LastKeyTime = $now
        Show-KeyTag $script:LastKeyLabel
      }
      if ($clicked) { $script:LastMouseTime = $now }
      Update-Look $pos[0] $pos[1]
      $state = 'idle'
      if (($now - $script:LastKeyTime) -lt 2500) { $state = 'typing' }
      elseif (($now - $script:LastMouseTime) -lt 2500) { $state = 'mouse' }
      Set-PetState $state
    } catch { Write-Log "键鼠检测失败: $_" }
  })

  # 按键字母标签自动隐藏
  $script:KeyTagTimer = New-Object System.Windows.Threading.DispatcherTimer
  $script:KeyTagTimer.Add_Tick({
    $script:KeyTagTimer.Stop()
    $script:El['KeyTag'].Visibility = [System.Windows.Visibility]::Collapsed
  })

  # 活动状态下持续给小反应（打字一缩一缩、握鼠标一跳一跳）
  $script:ReactionTimer = New-Object System.Windows.Threading.DispatcherTimer
  $script:ReactionTimer.Interval = [TimeSpan]::FromMilliseconds(300)
  $script:ReactionTimer.Add_Tick({
    if (-not [bool]$script:Cfg['键鼠同步']) { return }
    if ($script:PetState -eq 'typing') { Invoke-Squash }
    elseif ($script:PetState -eq 'mouse') { Invoke-Hop }
  })

  # ---------------- 右键菜单 ----------------
  function Build-Menu {
    $m = New-Object System.Windows.Controls.ContextMenu
    $m.FontFamily = 'Microsoft YaHei UI'
    $m.FontSize = 13

    $it = New-Object System.Windows.Controls.MenuItem
    $it.Header = '说句话'
    $it.Add_Click({ Say-Line })
    $m.Items.Add($it) | Out-Null

    $sep = New-Object System.Windows.Controls.Separator
    $m.Items.Add($sep) | Out-Null

    $miStyle = New-Object System.Windows.Controls.MenuItem
    $miStyle.Header = '换个造型'
    $dirs = @(Get-ChildItem -LiteralPath $script:StylesDir -Directory -ErrorAction SilentlyContinue | Sort-Object Name)
    foreach ($d in $dirs) {
      $si = New-Object System.Windows.Controls.MenuItem
      $si.Header = $d.Name
      $si.IsCheckable = $true
      $si.IsChecked = ($d.Name -eq [string]$script:Cfg['造型'])
      $si.Tag = $d.Name
      $si.Add_Click({
        param($s, $e)
        $nm = [string]$s.Tag
        $script:Cfg['造型'] = $nm
        Save-Cfg
        Apply-Style $nm
        Show-Bubble ('造型换成「{0}」啦' -f $nm)
      })
      $miStyle.Items.Add($si) | Out-Null
    }
    if ($dirs.Count -eq 0) {
      $si = New-Object System.Windows.Controls.MenuItem
      $si.Header = '（造型文件夹是空的）'
      $si.IsEnabled = $false
      $miStyle.Items.Add($si) | Out-Null
    }
    $miOpenStyle = New-Object System.Windows.Controls.MenuItem
    $miOpenStyle.Header = '打开造型文件夹…'
    $miOpenStyle.Add_Click({ Start-Process -FilePath 'explorer.exe' -ArgumentList ('"{0}"' -f $script:StylesDir) })
    $miStyle.Items.Add($miOpenStyle) | Out-Null
    $m.Items.Add($miStyle) | Out-Null

    $miPhoto = New-Object System.Windows.Controls.MenuItem
    $miPhoto.Header = '上传照片做造型…'
    $miPhoto.Add_Click({ Invoke-PhotoPicker })
    $m.Items.Add($miPhoto) | Out-Null

    $miVoiceUp = New-Object System.Windows.Controls.MenuItem
    $miVoiceUp.Header = '上传音频/视频当语音…'
    $miVoiceUp.Add_Click({ Invoke-AudioPicker })
    $m.Items.Add($miVoiceUp) | Out-Null

    $miVoiceDir = New-Object System.Windows.Controls.MenuItem
    $miVoiceDir.Header = '打开语音文件夹…'
    $miVoiceDir.Add_Click({
      $d = Get-CurVoiceDir
      Start-Process -FilePath 'explorer.exe' -ArgumentList ('"{0}"' -f $d)
    })
    $m.Items.Add($miVoiceDir) | Out-Null

    $miColor = New-Object System.Windows.Controls.MenuItem
    $miColor.Header = '换个配色'
    foreach ($k in $script:Palettes.Keys) {
      $ci = New-Object System.Windows.Controls.MenuItem
      $ci.Header = $k
      $ci.IsCheckable = $true
      $ci.IsChecked = ($k -eq [string]$script:Cfg['配色'])
      $ci.Tag = $k
      $ci.Add_Click({
        param($s, $e)
        $nm = [string]$s.Tag
        $script:Cfg['配色'] = $nm
        Save-Cfg
        Apply-Palette $nm
        Show-Bubble ('今天穿「{0}」色' -f $nm)
      })
      $miColor.Items.Add($ci) | Out-Null
    }
    $m.Items.Add($miColor) | Out-Null

    $miSize = New-Object System.Windows.Controls.MenuItem
    $miSize.Header = '大小'
    $sizes = @(@('小', 0.8), @('中', 1.0), @('大', 1.3), @('超大', 1.6))
    foreach ($s2 in $sizes) {
      $zi = New-Object System.Windows.Controls.MenuItem
      $zi.Header = $s2[0]
      $zi.IsCheckable = $true
      $zi.IsChecked = ([math]::Abs($script:Scale - [double]$s2[1]) -lt 0.01)
      $zi.Tag = $s2[1]
      $zi.Add_Click({
        param($s, $e)
        $script:Scale = [double]$s.Tag
        $script:Cfg['大小'] = $script:Scale
        Save-Cfg
        Apply-Size
        Position-Bubble
      })
      $miSize.Items.Add($zi) | Out-Null
    }
    $m.Items.Add($miSize) | Out-Null

    $sep2 = New-Object System.Windows.Controls.Separator
    $m.Items.Add($sep2) | Out-Null

    $miEdit = New-Object System.Windows.Controls.MenuItem
    $miEdit.Header = '编辑台词…'
    $miEdit.Add_Click({
      $dir = Join-Path $script:StylesDir ([string]$script:Cfg['造型'])
      if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
      $f = Join-Path $dir '台词.txt'
      if (-not (Test-Path -LiteralPath $f)) {
        Set-Content -LiteralPath $f -Value "# 一行一句台词；以 # 开头的行会被忽略`n今天也要开心呀～" -Encoding UTF8
      }
      Start-Process -FilePath 'notepad.exe' -ArgumentList ('"{0}"' -f $f)
      Load-Lines ([string]$script:Cfg['造型'])
    })
    $m.Items.Add($miEdit) | Out-Null

    $miHelp = New-Object System.Windows.Controls.MenuItem
    $miHelp.Header = '查看使用说明'
    $miHelp.Add_Click({
      $f = Join-Path $script:BaseDir '使用说明.txt'
      if (Test-Path -LiteralPath $f) { Start-Process -FilePath 'notepad.exe' -ArgumentList ('"{0}"' -f $f) }
      else { Show-Bubble '说明文件丢了，但右键菜单已经说明一切啦' }
    })
    $m.Items.Add($miHelp) | Out-Null

    $sep3 = New-Object System.Windows.Controls.Separator
    $m.Items.Add($sep3) | Out-Null

    $miTop = New-Object System.Windows.Controls.MenuItem
    $miTop.Header = '总在最前面'
    $miTop.IsCheckable = $true
    $miTop.IsChecked = [bool]$script:Cfg['置顶']
    $miTop.Add_Click({
      param($s, $e)
      $v = [bool]$s.IsChecked
      $script:Cfg['置顶'] = $v
      $script:Win.Topmost = $v
      $script:Bub.Topmost = $v
      Save-Cfg
    })
    $m.Items.Add($miTop) | Out-Null

    $miAuto = New-Object System.Windows.Controls.MenuItem
    $miAuto.Header = '自己会说话（每几分钟一句）'
    $miAuto.IsCheckable = $true
    $miAuto.IsChecked = [bool]$script:Cfg['自动说话']
    $miAuto.Add_Click({
      param($s, $e)
      $v = [bool]$s.IsChecked
      $script:Cfg['自动说话'] = $v
      Save-Cfg
    })
    $m.Items.Add($miAuto) | Out-Null

    $miVoice = New-Object System.Windows.Controls.MenuItem
    $miVoice.Header = '会说话出声（Ctrl+点我 快速开关）'
    $miVoice.IsCheckable = $true
    $miVoice.IsChecked = [bool]$script:Cfg['语音']
    $miVoice.Add_Click({
      param($s, $e)
      Set-Mute (-not [bool]$s.IsChecked)
    })
    $m.Items.Add($miVoice) | Out-Null

    $miSync = New-Object System.Windows.Controls.MenuItem
    $miSync.Header = '键鼠同步（跟着你打字/动鼠标动）'
    $miSync.IsCheckable = $true
    $miSync.IsChecked = [bool]$script:Cfg['键鼠同步']
    $miSync.Add_Click({
      param($s, $e)
      $script:Cfg['键鼠同步'] = [bool]$s.IsChecked
      Save-Cfg
      if (-not [bool]$s.IsChecked) {
        $script:PetState = 'idle'
        Show-StateFrame
        Reset-Look
      }
    })
    $m.Items.Add($miSync) | Out-Null

    $miReact = New-Object System.Windows.Controls.MenuItem
    $miReact.Header = '动作反应（跳一下/缩一下）'
    $miReact.IsCheckable = $true
    $miReact.IsChecked = [bool]$script:Cfg['动作反应']
    $miReact.Add_Click({
      param($s, $e)
      $script:Cfg['动作反应'] = [bool]$s.IsChecked
      Save-Cfg
    })
    $m.Items.Add($miReact) | Out-Null

    $miVol = New-Object System.Windows.Controls.MenuItem
    $miVol.Header = ('音量 {0}%' -f [int]$script:Cfg['音量'])
    foreach ($pair in @(@('静音', 0), @('30%', 30), @('70%', 70), @('100%', 100))) {
      $vi2 = New-Object System.Windows.Controls.MenuItem
      $vi2.Header = $pair[0]
      $vi2.IsCheckable = $true
      $vi2.IsChecked = ([int]$script:Cfg['音量'] -eq [int]$pair[1])
      $vi2.Tag = [int]$pair[1]
      $vi2.Add_Click({
        param($s, $e)
        $script:Cfg['音量'] = [int]$s.Tag
        Save-Cfg
        Apply-Volume
        Show-Bubble ('音量 {0}%' -f [int]$s.Tag)
      })
      $miVol.Items.Add($vi2) | Out-Null
    }
    $m.Items.Add($miVol) | Out-Null

    $miVoc = New-Object System.Windows.Controls.MenuItem
    $miVoc.Header = '声音'
    $vnames = @(Get-VoiceNames)
    foreach ($vn in $vnames) {
      $vi = New-Object System.Windows.Controls.MenuItem
      $vi.Header = $vn
      $vi.IsCheckable = $true
      $vi.IsChecked = ($vn -eq [string]$script:Cfg['音色'])
      $vi.Tag = $vn
      $vi.Add_Click({
        param($s, $e)
        $script:Cfg['音色'] = [string]$s.Tag
        Save-Cfg
        if ($script:Synth) {
          try { $script:Synth.Dispose() } catch { }
          $script:Synth = $null
        }
        # 试听音色时直接朗读，不走自有音频
        Show-Bubble '这个声音怎么样'
        $sv = Get-Synth
        if ($sv) {
          if ($script:Player) { try { $script:Player.Stop() } catch { } }
          $sv.SpeakAsyncCancelAll()
          $sv.SpeakAsync('这个声音怎么样') | Out-Null
        }
      })
      $miVoc.Items.Add($vi) | Out-Null
    }
    if ($vnames.Count -eq 0) {
      $vi = New-Object System.Windows.Controls.MenuItem
      $vi.Header = '（系统里没有可用的语音）'
      $vi.IsEnabled = $false
      $miVoc.Items.Add($vi) | Out-Null
    }
    $m.Items.Add($miVoc) | Out-Null

    $sep4 = New-Object System.Windows.Controls.Separator
    $m.Items.Add($sep4) | Out-Null

    $miExit = New-Object System.Windows.Controls.MenuItem
    $miExit.Header = '再见，先睡一会儿'
    $miExit.Add_Click({
      Save-Cfg
      try { $script:Bub.Close() } catch { }
      [System.Windows.Application]::Current.Shutdown()
    })
    $m.Items.Add($miExit) | Out-Null

    return $m
  }

  # ---------------- 事件 ----------------
  $script:Win.Add_MouseLeftButtonDown({
    param($sender, $e)
    if ($e.ChangedButton -ne [System.Windows.Input.MouseButton]::Left) { return }
    # Ctrl + 单击 = 声音开关
    if (([System.Windows.Input.Keyboard]::Modifiers -band [System.Windows.Input.ModifierKeys]::Control) -ne 0) {
      Set-Mute ([bool]$script:Cfg['语音'])
      $e.Handled = $true
      return
    }
    if ($e.ClickCount -eq 2) {
      Invoke-Hop
      Invoke-Squash
      Say-Line
      return
    }
    $w = $script:Win
    $l0 = $w.Left
    $t0 = $w.Top
    try { $w.DragMove() } catch { }
    $moved = ([math]::Abs($w.Left - $l0) + [math]::Abs($w.Top - $t0)) -gt 2
    if ($moved) {
      $script:Cfg['X'] = [int][math]::Round($w.Left)
      $script:Cfg['Y'] = [int][math]::Round($w.Top)
      Save-Cfg
    } else {
      Say-Line
    }
  })

  $script:Win.Add_MouseWheel({
    param($sender, $e)
    $v = 100
    try { $v = [int]$script:Cfg['音量'] } catch { }
    if ($e.Delta -gt 0) { $v += 10 } else { $v -= 10 }
    if ($v -lt 0) { $v = 0 }
    if ($v -gt 100) { $v = 100 }
    $script:Cfg['音量'] = $v
    Save-Cfg
    Apply-Volume
    if ($v -eq 0) { Show-Bubble '静音了（滚轮上下可以调回来）' }
    elseif (-not [bool]$script:Cfg['语音']) { Show-Bubble ('音量 {0}%，不过声音现在是关着的' -f $v) }
    else { Show-Bubble ('音量 {0}%' -f $v) }
    $e.Handled = $true
  })

  $script:Win.Add_MouseRightButtonUp({
    param($sender, $e)
    $mm = Build-Menu
    $script:Menu = $mm
    $mm.PlacementTarget = $script:Win
    $mm.IsOpen = $true
    $e.Handled = $true
  })

  $script:Win.Add_LocationChanged({
    Position-Bubble
  })

  $script:Win.Add_Closed({
    Save-Cfg
  })

  # 拖一张照片到桌宠身上，也能换造型
  $script:Win.AllowDrop = $true
  $script:Win.Add_DragEnter({
    param($s, $e)
    if ($e.Data.GetDataPresent([System.Windows.DataFormats]::FileDrop)) {
      $e.Effects = [System.Windows.DragDropEffects]::Copy
    } else {
      $e.Effects = [System.Windows.DragDropEffects]::None
    }
    $e.Handled = $true
  })
  $script:Win.Add_DragOver({
    param($s, $e)
    if ($e.Data.GetDataPresent([System.Windows.DataFormats]::FileDrop)) {
      $e.Effects = [System.Windows.DragDropEffects]::Copy
    } else {
      $e.Effects = [System.Windows.DragDropEffects]::None
    }
    $e.Handled = $true
  })
  $script:Win.Add_Drop({
    param($s, $e)
    try {
      $files = $e.Data.GetData([System.Windows.DataFormats]::FileDrop)
      $img = $null
      foreach ($f in $files) {
        if ($f -imatch '\.(png|jpg|jpeg|bmp|gif)$') { $img = $f; break }
      }
      if ($img) { Show-PhotoModeMenu $img }
      else {
        $aud = @()
        foreach ($f in $files) {
          if ($f -imatch '\.(wav|mp3|wma|m4a|mp4|m4v|mov|wmv|avi)$') { $aud += $f }
        }
        if ($aud.Count -gt 0) { Add-AudioFiles $aud }
        else { Show-Bubble '这个文件既不是图片也不是声音/视频，给我 png/jpg 或 mp3/mp4 吧' }
      }
    } catch {
      Write-Log "拖放处理失败: $_"
    }
    $e.Handled = $true
  })

  $script:Win.Add_Loaded({
    $script:GreetTimer.Start()
  })



  # ---------------- 命令行测试入口 ----------------
  if ($args -contains '--photo-test') {
    $idx = [array]::IndexOf($args, '--photo-test')
    $pPic = [string]$args[$idx + 1]
    $moPic = 'cut'
    if ($args.Count -gt ($idx + 2)) { $moPic = [string]$args[$idx + 2] }
    $nm = New-PhotoStyle $pPic $moPic
    Write-Host ('RESULT=' + $nm + '|' + [string]$script:LastNote)
    exit 0
  }

  # ---------------- 启动 ----------------
  Apply-Size
  Apply-Position
  Apply-Style ([string]$script:Cfg['造型'])

  $script:Win.Topmost = [bool]$script:Cfg['置顶']
  $script:Bub.Topmost = [bool]$script:Cfg['置顶']

  $iv = [double]$script:Cfg['说话间隔']
  if ($iv -lt 20) { $iv = 150 }
  $script:IdleTimer.Interval = [TimeSpan]::FromSeconds($iv)

  # 呼吸
  $bAnim = [System.Windows.Media.Animation.DoubleAnimation]::new(1.0, 0.965, [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(1700)))
  $bAnim.AutoReverse = $true
  $bAnim.RepeatBehavior = [System.Windows.Media.Animation.RepeatBehavior]::Forever
  $ease2 = [System.Windows.Media.Animation.SineEase]::new()
  $ease2.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseInOut
  $bAnim.EasingFunction = $ease2
  $script:El['Breath'].BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $bAnim)

  $script:BlinkTimer.Start()
  $script:IdleTimer.Start()
  $script:StateTimer.Start()
  $script:ReactionTimer.Start()

  $app = New-Object System.Windows.Application
  $app.ShutdownMode = [System.Windows.ShutdownMode]::OnMainWindowClose
  $app.Add_DispatcherUnhandledException({
    param($sender, $e)
    Write-Log ("界面异常: " + $e.Exception.ToString())
    $e.Handled = $true
  })
  $app.Run($script:Win) | Out-Null

  Write-Log '正常退出'
} catch {
  $msg = ($_ | Out-String)
  Write-Log ("启动失败: " + $msg)
  try {
    [System.Windows.MessageBox]::Show("桌宠启动失败：`n$($_.Exception.Message)`n`n详细信息见 运行日志.txt", '豆包桌宠') | Out-Null
  } catch { }
  exit 1
}
