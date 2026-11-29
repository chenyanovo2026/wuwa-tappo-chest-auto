// Wuwa Tappo 宝箱自动领取 - 图形安装器 / graphical installer
//
// 编译 / build:  csc /target:winexe /resource:payload.zip,payload.zip /out:Setup.exe Setup.cs
// 目标：下载的人双击一个 exe 就能装好，并且能自己选安装位置、切换界面语言。
//
// 特性 / features
//   * 自定义安装目录（记住上次选择，卸载时也能找回）
//   * 中 / 英界面，安装前就能切（默认跟随系统语言）
//   * 无声模式：Setup.exe /silent [/dir:"D:\tools\x"] [/lang:en] [/uninstall]
//   * 卸载复用装在同一目录下的 install.ps1，路径存在 HKCU\Software\WuwaTappoChestAuto

using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Text;
using System.Windows.Forms;
using Microsoft.Win32;

namespace WuwaTappoChestAutoSetup
{
    internal static class Program
    {
        private const string RegKey = @"Software\WuwaTappoChestAuto";
        private const string StartupEntry = "WuwaTappoChestAuto.vbs";

        private static bool En = false;
        private static string LastError = "";

        private static string T(string zh, string en) { return En ? en : zh; }

        private static string DefaultDir()
        {
            string local = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            return Path.Combine(local, "WuwaTappoChestAuto");
        }

        private static string RegGet(string name)
        {
            try
            {
                using (RegistryKey k = Registry.CurrentUser.OpenSubKey(RegKey))
                {
                    if (k == null) return null;
                    object v = k.GetValue(name);
                    return v == null ? null : v.ToString();
                }
            }
            catch { return null; }
        }

        private static void RegSet(string name, string value)
        {
            try
            {
                using (RegistryKey k = Registry.CurrentUser.CreateSubKey(RegKey))
                {
                    if (k != null) k.SetValue(name, value ?? "");
                }
            }
            catch { }
        }

        private static bool ChineseOs()
        {
            try
            {
                return System.Globalization.CultureInfo.CurrentUICulture.TwoLetterISOLanguageName
                    .Equals("zh", StringComparison.OrdinalIgnoreCase);
            }
            catch { return false; }
        }

        /// <summary>安装目录：优先用上次安装的位置，其次 %LOCALAPPDATA%。</summary>
        private static string CurrentDir()
        {
            string saved = RegGet("InstallDir");
            if (!string.IsNullOrEmpty(saved)) return saved;
            return DefaultDir();
        }

        [STAThread]
        private static int Main(string[] args)
        {
            bool silent = false, uninstall = false;
            string dirArg = null, langArg = null;
            foreach (string a in args)
            {
                string s = a.Trim();
                string low = s.ToLowerInvariant();
                if (low == "/silent" || low == "-silent" || low == "-s") silent = true;
                if (low == "/uninstall" || low == "-uninstall" || low == "-u") uninstall = true;
                if (low.StartsWith("/dir:") || low.StartsWith("-dir:")) dirArg = s.Substring(5).Trim('"');
                if (low.StartsWith("/lang:") || low.StartsWith("-lang:")) langArg = s.Substring(6).Trim('"');
            }

            // 语言：命令行 > 上次选择 > 系统
            string savedLang = RegGet("Lang");
            if (!string.IsNullOrEmpty(langArg))
                En = langArg.StartsWith("en", StringComparison.OrdinalIgnoreCase);
            else if (!string.IsNullOrEmpty(savedLang))
                En = savedLang.Equals("en", StringComparison.OrdinalIgnoreCase);
            else
                En = !ChineseOs();

            if (silent)
            {
                string dir = string.IsNullOrEmpty(dirArg) ? CurrentDir() : dirArg;
                if (uninstall) return DoUninstall(true, dir);
                return DoInstall(true, dir);
            }

            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            return ShowUi();
        }

        // ---------------------------------------------------------------- UI

        private static Form F;
        private static Label LTitle, LDesc, LLang, LDir, LStatus, LFoot;
        private static RadioButton RbZh, RbEn;
        private static TextBox TxtDir;
        private static Button BBrowse, BInstall, BUninstall, BQuit, BOpen;
        private static GroupBox GbOptions;

        private static int ShowUi()
        {
            F = new Form();
            F.ClientSize = new Size(540, 350);
            F.FormBorderStyle = FormBorderStyle.FixedDialog;
            F.MaximizeBox = false;
            F.MinimizeBox = true;
            F.StartPosition = FormStartPosition.CenterScreen;
            F.Font = new Font("Microsoft YaHei UI", 9f);

            LTitle = new Label();
            LTitle.Font = new Font("Microsoft YaHei UI", 13f, FontStyle.Bold);
            LTitle.SetBounds(22, 16, 496, 30);
            F.Controls.Add(LTitle);

            LDesc = new Label();
            LDesc.SetBounds(22, 52, 496, 44);
            F.Controls.Add(LDesc);

            GbOptions = new GroupBox();
            GbOptions.SetBounds(16, 104, 508, 132);
            F.Controls.Add(GbOptions);

            LLang = new Label();
            LLang.SetBounds(14, 26, 90, 22);
            GbOptions.Controls.Add(LLang);

            RbZh = new RadioButton();
            RbZh.Text = "中文";
            RbZh.SetBounds(108, 24, 70, 24);
            RbZh.Checked = !En;
            RbZh.CheckedChanged += delegate
            {
                if (RbZh.Checked) { En = false; RegSet("Lang", "zh"); ApplyLang(); }
            };
            GbOptions.Controls.Add(RbZh);

            RbEn = new RadioButton();
            RbEn.Text = "English";
            RbEn.SetBounds(182, 24, 90, 24);
            RbEn.Checked = En;
            RbEn.CheckedChanged += delegate
            {
                if (RbEn.Checked) { En = true; RegSet("Lang", "en"); ApplyLang(); }
            };
            GbOptions.Controls.Add(RbEn);

            LDir = new Label();
            LDir.SetBounds(14, 66, 90, 22);
            GbOptions.Controls.Add(LDir);

            TxtDir = new TextBox();
            TxtDir.SetBounds(108, 63, 300, 24);
            TxtDir.Text = CurrentDir();
            GbOptions.Controls.Add(TxtDir);

            BBrowse = new Button();
            BBrowse.SetBounds(414, 62, 80, 26);
            BBrowse.Click += delegate { BrowseForDir(); };
            GbOptions.Controls.Add(BBrowse);

            BOpen = new Button();
            BOpen.SetBounds(108, 96, 120, 26);
            BOpen.Click += delegate { OpenDir(TxtDir.Text.Trim()); };
            GbOptions.Controls.Add(BOpen);

            LStatus = new Label();
            LStatus.ForeColor = Color.DimGray;
            LStatus.SetBounds(238, 100, 256, 20);
            GbOptions.Controls.Add(LStatus);

            BInstall = new Button();
            BInstall.SetBounds(22, 250, 160, 46);
            BInstall.Click += delegate
            {
                BInstall.Enabled = false;
                Application.DoEvents();
                string dir = (TxtDir.Text ?? "").Trim().Trim('"');
                if (!ValidateDir(dir)) { BInstall.Enabled = true; return; }
                int rc = DoInstall(false, dir);
                BInstall.Enabled = true;
                if (rc == 0)
                    MessageBox.Show(F,
                        T("安装完成。\r\n\r\n它已经在后台运行，之后每次开机都会自动启动；宝箱冷却结束（每 30 分钟）时会自动领取。\r\n\r\n安装位置：",
                          "Installed. It is already running in the background and will start at every logon; chests are claimed automatically when the 30-minute cooldown ends.\r\n\r\nLocation: ")
                        + dir + Environment.NewLine + Environment.NewLine
                        + T("日志：", "Log: ") + Path.Combine(dir, "chest_auto.log"),
                        T("安装完成", "Done"), MessageBoxButtons.OK, MessageBoxIcon.Information);
                else
                    MessageBox.Show(F, T("安装失败：\r\n\r\n", "Install failed:\r\n\r\n") + LastError,
                        T("出错了", "Error"), MessageBoxButtons.OK, MessageBoxIcon.Error);
            };
            F.Controls.Add(BInstall);

            BUninstall = new Button();
            BUninstall.SetBounds(192, 250, 130, 46);
            BUninstall.Click += delegate
            {
                if (MessageBox.Show(F,
                        T("卸载后会删除开机自启并停止自动领取。桌宠本身不受影响。继续？",
                          "Uninstalling removes the autostart entry and stops the auto-claimer. The pet itself is untouched. Continue?"),
                        T("确认卸载", "Confirm"), MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes)
                    return;
                DoUninstall(false, (TxtDir.Text ?? "").Trim().Trim('"'));
                MessageBox.Show(F,
                    T("已卸载。", "Uninstalled."),
                    T("卸载完成", "Done"), MessageBoxButtons.OK, MessageBoxIcon.Information);
            };
            F.Controls.Add(BUninstall);

            BQuit = new Button();
            BQuit.SetBounds(332, 250, 100, 46);
            BQuit.Click += delegate { F.Close(); };
            F.Controls.Add(BQuit);

            LFoot = new Label();
            LFoot.ForeColor = Color.DimGray;
            LFoot.SetBounds(22, 304, 496, 40);
            F.Controls.Add(LFoot);

            ApplyLang();
            UpdateStatus();
            Application.Run(F);
            return 0;
        }

        private static void ApplyLang()
        {
            F.Text = T("Wuwa Tappo 宝箱自动领取 - 安装程序", "Wuwa Tappo Chest Auto-Claimer - Setup");
            LTitle.Text = T("Wuwa Tappo 宝箱自动领取", "Wuwa Tappo Chest Auto-Claimer") + "  v" + PayloadVersion();
            LDesc.Text = T("桌宠宝箱冷却好了会自动领取，不用手点。全程后台运行：不移动鼠标、不抢焦点、不弹窗。",
                           "Claims the pet chest automatically when its cooldown ends. Runs invisibly: no cursor movement, no focus stealing, no popups.");
            GbOptions.Text = T("选项", "Options");
            LLang.Text = T("界面语言", "Language");
            LDir.Text = T("安装位置", "Install to");
            BBrowse.Text = T("浏览…", "Browse...");
            BOpen.Text = T("打开安装目录", "Open folder");
            BInstall.Text = T("安装 / 更新", "Install / Update");
            BUninstall.Text = T("卸载", "Uninstall");
            BQuit.Text = T("退出", "Quit");
            LFoot.Text = T("提示：这个 exe 没有数字签名，Windows 可能提示“已保护你的电脑”，点“更多信息 → 仍要运行”即可。",
                           "Note: this exe is unsigned, so Windows SmartScreen may warn you. Click \"More info\" then \"Run anyway\".");
            UpdateStatus();
        }

        private static void UpdateStatus()
        {
            string dir = (TxtDir.Text ?? "").Trim();
            string ps = Path.Combine(dir, "install.ps1");
            if (Directory.Exists(dir) && File.Exists(ps))
                LStatus.Text = T("检测到已安装，可覆盖升级", "Existing install found - will update");
            else
                LStatus.Text = "";
        }

        private static void BrowseForDir()
        {
            using (FolderBrowserDialog dlg = new FolderBrowserDialog())
            {
                dlg.Description = T("选择安装位置", "Choose the install folder");
                dlg.ShowNewFolderButton = true;
                string cur = (TxtDir.Text ?? "").Trim();
                if (Directory.Exists(cur)) dlg.SelectedPath = cur;
                if (dlg.ShowDialog(F) == DialogResult.OK)
                {
                    // 用户选的是父目录时，再补一层产品文件夹，避免文件散落
                    string picked = dlg.SelectedPath;
                    if (!picked.TrimEnd('\\').EndsWith("WuwaTappoChestAuto", StringComparison.OrdinalIgnoreCase))
                        picked = Path.Combine(picked, "WuwaTappoChestAuto");
                    TxtDir.Text = picked;
                    UpdateStatus();
                }
            }
        }

        private static void OpenDir(string dir)
        {
            try
            {
                if (!Directory.Exists(dir)) { Directory.CreateDirectory(dir); }
                Process.Start("explorer.exe", "\"" + dir + "\"");
            }
            catch (Exception ex) { MessageBox.Show(F, ex.Message, T("出错了", "Error")); }
        }

        private static bool ValidateDir(string dir)
        {
            if (string.IsNullOrEmpty(dir)) { return Warn(T("请先选一个安装位置。", "Please choose an install folder.")); }
            try
            {
                if (Path.GetFullPath(dir).TrimEnd('\\').Length <= 3)
                    return Warn(T("不能装在盘符根目录，请选一个子文件夹。", "Do not install into a drive root; pick a subfolder."));
            }
            catch (Exception ex) { return Warn(ex.Message); }

            if (dir.IndexOf("WuwaTappo", StringComparison.OrdinalIgnoreCase) >= 0 &&
                dir.IndexOf("WuwaTappoChestAuto", StringComparison.OrdinalIgnoreCase) < 0)
            {
                if (MessageBox.Show(F,
                        T("这个目录看起来是桌宠自己的安装目录。桌宠更新时会整目录替换，脚本会被清掉。\n\n仍然装在这里吗？",
                          "This looks like the pet's own install folder. The pet replaces that folder when it updates, which would delete these files.\n\nInstall here anyway?"),
                        T("位置有风险", "Risky location"), MessageBoxButtons.YesNo, MessageBoxIcon.Warning) != DialogResult.Yes)
                    return false;
            }

            try
            {
                Directory.CreateDirectory(dir);
                string probe = Path.Combine(dir, ".write-test");
                File.WriteAllText(probe, "ok");
                File.Delete(probe);
            }
            catch (UnauthorizedAccessException)
            {
                return Warn(T("没有写入权限。请换一个目录，例如 D:\\tools\\WuwaTappoChestAuto（不要选 Program Files）。",
                              "No write permission there. Pick another folder, e.g. D:\\tools\\WuwaTappoChestAuto (avoid Program Files)."));
            }
            catch (Exception ex) { return Warn(ex.Message); }
            return true;
        }

        private static bool Warn(string msg)
        {
            MessageBox.Show(F, msg, T("无法使用这个位置", "Invalid location"), MessageBoxButtons.OK, MessageBoxIcon.Warning);
            return false;
        }

        // ------------------------------------------------------------ actions

        private static string RunPs(string script, string extraArgs, int timeoutMs)
        {
            ProcessStartInfo psi = new ProcessStartInfo("powershell.exe");
            psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + script + "\" " + extraArgs;
            psi.UseShellExecute = false;
            psi.RedirectStandardOutput = true;
            psi.RedirectStandardError = true;
            psi.CreateNoWindow = true;
            using (Process p = Process.Start(psi))
            {
                string o = p.StandardOutput.ReadToEnd();
                string e = p.StandardError.ReadToEnd();
                if (!p.WaitForExit(timeoutMs)) { try { p.Kill(); } catch { } }
                string all = (o + "\r\n" + e).Trim();
                LastError = (p.HasExited && p.ExitCode != 0) ? all : "";
                return all;
            }
        }

        /// <summary>zip 里通常有一层 wuwa-tappo-chest-auto/，全都在同一顶层目录时剥掉。</summary>
        private static string CommonRoot(ZipArchive za)
        {
            string prefix = null;
            foreach (ZipArchiveEntry e in za.Entries)
            {
                string n = e.FullName.Replace('\\', '/');
                if (n.Length == 0) continue;
                int slash = n.IndexOf('/');
                if (slash < 0) return "";
                string seg = n.Substring(0, slash + 1);
                if (prefix == null) prefix = seg;
                else if (prefix != seg) return "";
            }
            return prefix == null ? "" : prefix;
        }

        private static ZipArchive OpenPayload(out Stream stream)
        {
            stream = Assembly.GetExecutingAssembly().GetManifestResourceStream("payload.zip");
            if (stream == null) throw new InvalidOperationException("payload.zip resource missing");
            return new ZipArchive(stream, ZipArchiveMode.Read);
        }

        private static string PayloadVersion()
        {
            try
            {
                Stream s;
                using (ZipArchive za = OpenPayload(out s))
                {
                    foreach (ZipArchiveEntry e in za.Entries)
                    {
                        if (e.FullName.EndsWith("version.txt", StringComparison.OrdinalIgnoreCase))
                        {
                            using (StreamReader r = new StreamReader(e.Open()))
                                return r.ReadToEnd().Trim();
                        }
                    }
                }
            }
            catch { }
            return "1.0.2";
        }

        private static bool ExtractPayload(string dest)
        {
            Stream s;
            using (ZipArchive za = OpenPayload(out s))
            {
                string root = CommonRoot(za);
                foreach (ZipArchiveEntry entry in za.Entries)
                {
                    string rel = entry.FullName.Replace('\\', '/');
                    if (root.Length > 0)
                    {
                        if (!rel.StartsWith(root)) continue;
                        rel = rel.Substring(root.Length);
                    }
                    if (rel.Length == 0) continue;
                    string target = Path.Combine(dest, rel.Replace('/', Path.DirectorySeparatorChar));
                    if (rel.EndsWith("/")) { Directory.CreateDirectory(target); continue; }
                    string d = Path.GetDirectoryName(target);
                    if (!string.IsNullOrEmpty(d)) Directory.CreateDirectory(d);
                    entry.ExtractToFile(target, true);
                }
            }
            return true;
        }

        private static int DoInstall(bool silent, string dir)
        {
            try
            {
                dir = (dir ?? "").Trim().Trim('"');
                if (dir.Length == 0) dir = CurrentDir();
                Directory.CreateDirectory(dir);

                // 先停掉在跑的老实例（可能装在别的目录，也可能是这个目录）
                string oldPs = Path.Combine(dir, "install.ps1");
                if (File.Exists(oldPs)) RunPs(oldPs, "-Uninstall", 30000);
                string prev = RegGet("InstallDir");
                if (!string.IsNullOrEmpty(prev) &&
                    !prev.TrimEnd('\\').Equals(dir.TrimEnd('\\'), StringComparison.OrdinalIgnoreCase))
                {
                    string prevPs = Path.Combine(prev, "install.ps1");
                    if (File.Exists(prevPs)) RunPs(prevPs, "-Uninstall", 30000);
                }

                if (!ExtractPayload(dir)) return 1;

                string ps = Path.Combine(dir, "install.ps1");
                if (!File.Exists(ps)) { LastError = "install.ps1 missing after extraction: " + ps; return 1; }
                RunPs(ps, "", 60000);
                if (LastError.Length > 0) return 1;

                RegSet("InstallDir", dir);
                RegSet("Lang", En ? "en" : "zh");
                return 0;
            }
            catch (Exception ex)
            {
                LastError = ex.Message;
                return 1;
            }
        }

        private static int DoUninstall(bool silent, string dir)
        {
            try
            {
                string target = dir;
                if (string.IsNullOrEmpty(target)) target = CurrentDir();
                string ps = Path.Combine(target, "install.ps1");
                if (File.Exists(ps))
                {
                    RunPs(ps, "-Uninstall", 30000);
                    return 0;
                }
                // 兜底：脚本没了也能把自启项清掉
                string startup = Environment.GetFolderPath(Environment.SpecialFolder.Startup);
                string vbs = Path.Combine(startup, StartupEntry);
                if (File.Exists(vbs)) File.Delete(vbs);
                return 0;
            }
            catch (Exception ex)
            {
                LastError = ex.Message;
                return 1;
            }
        }
    }
}
