"""离线检查脚本语法和文档中的原始模板，不执行任何安装命令。"""
import re
import subprocess
import sys
from pathlib import Path

root = Path(__file__).resolve().parents[1]
project = root / "vps-init"
for script in sorted(project.rglob("*.sh")):
    shell = "sh" if script.name == "main-init.sh" else "bash"
    subprocess.run([shell, "-n", str(script)], check=True)

source = Path(sys.argv[1]) if len(sys.argv) > 1 else root / "VPS初始化流程.md"
blocks = re.findall(rb"^\x60{3}(\w*)\n(.*?)^\x60{3}", source.read_bytes(), re.M | re.S)
templates = {
    b"json": [
        "sing-box/line.json", "sing-box/exit.json",
        "xray/line.json", "xray/exit.json",
    ],
    b"nginx": [
        "nginx/nginx.conf", "nginx/stream-conf.d/443-sni.conf",
        "nginx/conf.d/default-deny.conf", "nginx/evacm/main.conf",
        "nginx/AniGallery/main.conf", "nginx/snippets/eva-headers.conf",
        "nginx/evacm/custom.eva.cm.conf", "nginx/AniGallery/custom.eva.cm.conf",
        "nginx/evacm/custom.cco.moe.conf", "nginx/AniGallery/custom.cco.moe.conf",
    ],
    b"toml": [
        "realm/config.toml", "starship/apple.toml", "starship/ghostty.toml",
        "starship/vscode.toml", "starship/default.toml",
    ],
}
for language, names in templates.items():
    originals = [data for tag, data in blocks if tag == language]
    if len(originals) != len(names):
        sys.exit(f"{language.decode()} 模板数量与文档不符")
    for name, data in zip(names, originals):
        if (project / "configs" / name).read_bytes() != data:
            sys.exit(f"{name} 与文档内容不一致")
print("脚本语法检查通过，JSON、Nginx、TOML 模板逐字节一致。")
