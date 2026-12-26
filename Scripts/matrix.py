"""Regenerate the status table without editing the upstream feature list."""
from pathlib import Path
import re
source=Path("offline100.md").read_text()
rows=re.findall(r"^### (\d+) (.+)\n\n\*\*(.)\*\*　(.+)",source,re.M)
assert [int(i) for i,*_ in rows]==list(range(1,101))
first=set("02 04 05 10 14 15 16 17 18 19 21 22 27 34 36 37 38 40 41 44 45 66 67 68 70 86 89 94 95 96".split())
limits=dict(re.findall(r"^\| (\d+) \| [^|]+ \| (.+) \|$",source,re.M))
status={}
out=["# DocFlow 100 项功能矩阵","","按 [原文件](../offline100.md) 编号。★ 为本次指定的 30 项。离线与系统列是技术目标，真机验收另计。库列列出当前实现或评估候选，未发布项均需复审。SDK 表示 Apple 系统条款。","","编号|功能|状态|方式|离线|库|iOS|难点|商用许可|测试|下一步","---|---|---|---|---|---|---|---|---|---|---"]
for n,title,kind,body in rows:
    parts=body.split("。")
    method=parts[0]
    challenge=limits.get(n) or "。".join(parts[1:]).strip("。") or method
    lib=", ".join(l for l in "docx PptxGenJS Mammoth Ink ExcelJS jsdiff OpenCV ZIPFoundation GRDB signature_pad pdf-lib whisper.cpp llama.cpp markmap ZXing".split() if l in body) or "—"
    state="待开发" if n in first else "规划"
    test="未测"
    nextstep="原型验证" if kind=="难" else "样本验证与断网回归"
    if n in {"91","92"}: state,nextstep="关闭","离线版排除"
    if n in status: state,method,lib,challenge,test,nextstep=status[n]
    license="SDK" if lib=="—" else {"iToolbox":"Apache-2.0","ZIPFoundation":"MIT"}.get(lib,"候选待审")
    offline={"91":"否，局域网","92":"否，云","11":"仅本地 HTML"}.get(n,"需本机资源" if 76<=int(n)<=85 else "待验证" if kind=="难" else "可本地")
    out.append("|".join([n+(" ★" if n in first else ""),title.replace("⭐ ",""),state,method,offline,lib,{"78":"18+","02":"17+ / 26 结构","44":"17+ / 26 结构"}.get(n,"17+"),challenge,license,test,nextstep]))
Path("Docs/FeatureMatrix.md").write_text("\n".join(out)+"\n")
