// Wuwa Tappo 宝箱自动领取 - 图形安装器
// 编译：csc /target:winexe /resource:payload.zip,payload.zip /out:Setup.exe Setup.cs
// 目标：让下载的人双击一个 exe 就装好，不用碰 .bat / .ps1。

using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Windows.Forms;

namespace WuwaTappoChestAutoSetup
{
    internal static class Program
    {
        private const string ProductName = "Wuwa Tappo 宝箱自动领取";

        private static string InstallDir()
        {
            string local = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            return Path.Combine(local, "WuwaTappoChestAuto");
        }

        private static string ReadVersion()
        {
            try
            {
                string p = Path.Combine(InstallDir(), "version.txt");
                if (File.Exists(p))
                {
                    string v = File.ReadAllText(p).Trim();
                    if (v.Length > 0) return v;
                }
            }
            catch { }
            return "1.0.1";
        }

        [STAThread]
        private static int Main(string[] args)
        {
            bool silent = false;
            bool uninstall = false;
            foreach (string a in args)
            {
                string s = a.Trim().ToLowerInvariant();
                if (s == "/silent" || s == "-silent" || s == "-s") silent = true;
                if (s == "/uninstall" || s == "-uninstall" || s == "-u") uninstall = true;
            }

            if (silent)
            {
                if (uninstall) return DoUninstall();
                return DoInstall();
            }

            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            return ShowUi();
        }

        private static int ShowUi()
        {
            Form f = new Form();
            f.Text = ProductName + " 安装程序";
            f.ClientSize = new Size(470, 290);
            f.FormBorderStyle = FormBorderStyle.FixedDialog;
            f.MaximizeBox = false;
            f.MinimizeBox = true;
            f.StartPosition = FormStartPosition.CenterScreen;
            f.Font = new Font("Microsoft YaHei UI", 9f);

            Label title = new Label();
            title.Text = ProductName;
            title.Font = new Font("Microsoft YaHei UI", 13f, FontStyle.Bold);
            title.SetBounds(22, 18, 400, 30);
            f.Controls.Add(title);

            Label desc = new Label();
            desc.Text = "桌面宠物 Wuwa Tappo 的宝箱冷却好了会自动领取，不用手点。\r\n"
                + "全程后台运行：不移动鼠标、不抢焦点、不弹窗、不需要管理员权限。";
            desc.SetBounds(22, 56, 415, 46);
            f.Controls.Add(desc);

            Label where = new Label();
            where.Text = "安装位置：" + InstallDir();
            where.ForeColor = Color.DimGray;
            where.SetBounds(22, 108, 415, 20);
            f.Controls.Add(where);

            Button install = new Button();
            install.Text = "安装 / 更新";
            install.SetBounds(22, 150, 150, 44);
            install.Click += delegate
            {
                install.Enabled = false;
                int rc = DoInstall();
                install.Enabled = true;
                if (rc == 0)
                {
                    MessageBox.Show(f,
                        "安装完成。\r\n\r\n它已经在后台运行了，之后每次开机都会自动启动。\r\n"
                        + "宝箱冷却结束（每 30 分钟）时会自动领取。\r\n\r\n"
                        + "日志：" + Path.Combine(InstallDir(), "chest_auto.log"),
                        ProductName, MessageBoxButtons.OK, MessageBoxIcon.Information);
                }
                else
                {
                    MessageBox.Show(f, "安装失败，请把下面的文字发给我：\r\n\r\n" + LastError,
                        ProductName, MessageBoxButtons.OK, MessageBoxIcon.Error);
                }
            };
            f.Controls.Add(install);

            Button remove = new Button();
            remove.Text = "卸载";
            remove.SetBounds(186, 150, 110, 44);
            remove.Click += delegate
            {
                DialogResult r = MessageBox.Show(f, "卸载后会删除开机自启并停止自动领取。继续？",
                    ProductName, MessageBoxButtons.YesNo, MessageBoxIcon.Question);
                if (r != DialogResult.Yes) return;
                DoUninstall();
                MessageBox.Show(f, "已卸载。桌宠本身不受影响。", ProductName,
                    MessageBoxButtons.OK, MessageBoxIcon.Information);
                f.Close();
            };
            f.Controls.Add(remove);

            Button quit = new Button();
            quit.Text = "退出";
            quit.SetBounds(310, 150, 110, 44);
            quit.Click += delegate { f.Close(); };
            f.Controls.Add(quit);

            Label foot = new Label();
            foot.Text = "提示：这个 exe 没有数字签名，Windows 可能提示“已保护你的电脑”，点“更多信息 → 仍要运行”即可。";
            foot.ForeColor = Color.DimGray;
            foot.SetBounds(22, 206, 428, 62);
            f.Controls.Add(foot);

            Application.Run(f);
            return 0;
        }

        private static string LastError = "";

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
                if (p.HasExited && p.ExitCode != 0) LastError = all;
                return all;
            }
        }

        /// <summary>
        /// 下载包里的 zip 通常带一层顶层目录（wuwa-tappo-chest-auto/）。
        /// 若所有条目都在同一个顶层目录下，返回它的前缀（含结尾斜杠），解压时剥掉。
        /// </summary>
        private static string CommonRoot(ZipArchive za)
        {
            string prefix = null;
            foreach (ZipArchiveEntry e in za.Entries)
            {
                string n = e.FullName.Replace('\\', '/');
                if (n.Length == 0) continue;
                int slash = n.IndexOf('/');
                if (slash < 0) return "";                       // 有顶层的散文件 → 不剥
                string seg = n.Substring(0, slash + 1);
                if (prefix == null) prefix = seg;
                else if (prefix != seg) return "";              // 多个顶层目录 → 不剥
            }
            return prefix == null ? "" : prefix;
        }

        private static bool ExtractPayload(string dest)
        {
            Assembly asm = Assembly.GetExecutingAssembly();
            using (Stream s = asm.GetManifestResourceStream("payload.zip"))
            {
                if (s == null) { LastError = "找不到内嵌的 payload.zip"; return false; }
                using (ZipArchive za = new ZipArchive(s, ZipArchiveMode.Read))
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
                        if (rel.EndsWith("/"))
                        {
                            Directory.CreateDirectory(target);
                            continue;
                        }
                        string dir = Path.GetDirectoryName(target);
                        if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
                        entry.ExtractToFile(target, true);
                    }
                }
            }
            return true;
        }

        private static int DoInstall()
        {
            try
            {
                string dest = InstallDir();
                Directory.CreateDirectory(dest);

                // 先停掉可能在跑的老实例，避免文件占用
                string oldInstall = Path.Combine(dest, "install.ps1");
                if (File.Exists(oldInstall)) RunPs(oldInstall, "-Uninstall", 30000);

                if (!ExtractPayload(dest)) return 1;

                string ps = Path.Combine(dest, "install.ps1");
                if (!File.Exists(ps)) { LastError = "解压后找不到 install.ps1：" + ps; return 1; }
                RunPs(ps, "", 60000);
                if (LastError.Length > 0) return 1;
                return 0;
            }
            catch (Exception ex)
            {
                LastError = ex.Message;
                return 1;
            }
        }

        private static int DoUninstall()
        {
            try
            {
                string ps = Path.Combine(InstallDir(), "install.ps1");
                if (File.Exists(ps))
                {
                    RunPs(ps, "-Uninstall", 30000);
                    return 0;
                }
                // 兜底：直接删自启项
                string startup = Environment.GetFolderPath(Environment.SpecialFolder.Startup);
                string vbs = Path.Combine(startup, "WuwaTappoChestAuto.vbs");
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
