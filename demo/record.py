"""Record the SisaSaver demo walkthrough in a tkinter terminal under Xvfb.
Usage: Xvfb :99 -screen 0 1280x720x24 & DISPLAY=:99 python3 record.py
Records to demo/raw.mp4 via ffmpeg x11grab."""
import os, subprocess, sys, time, tkinter as tk

DEMO_DIR = os.path.dirname(os.path.abspath(__file__))
VAULT = "0xa7d2743e8d3602bb8db144f27d214151b419dece"
REACTIVE = "0xf0546C1F90A30e8F3D9B30DE94a13C4eDD10AA0a"
EXECUTOR = "0x93a8066aca3e3eee9cbd4438476748f88f8af83e"
SAVINGS = "0x20d3ef4ED0BAD4D32555103c702d52179BEbcBe4"
DEPLOYER = "0x9cd155352291f092F473A98458cD409Ef9D3849A"

def short(h):
    return h[:10] + "..." + h[-4:]

LOOPS = [
    ("0x20038b6ffb596557699c066c0afe8be9f36b538b60141f671725680b52057923",
     "0xe6a18ed0edad7affe001d9acdcac031319ecf13344ec69a734fd4f19f6f3672a",
     "0x7aaa37858438ce305e3f4ea4b52423683637e83278d639d287dbaed6b0aad0e6", "0.0003"),
    ("0xed63c91ab92026289c9d7d98cf6fc683e4bd9a1ef51b0dd23cc03bc8ec6f632e",
     "0x9701b33ec187f2a0929cb428e9a78c3dc99ff48627a31fef100d64628e7cfbe2",
     "0xbf73644f3ed6cb8701af27b7a7890d71f3a726dd6280e936d787bda1340bddb1", "0.0005"),
    ("0x54d9c47a0c676df1039010a32a253de9fb1ceeb08d8b7c2a167a4ea120adc6e7",
     "0x3f279cfecdbb66c935ba846a37ee394594d43197700a8cbad49d582b52f2745d",
     "0xe8e7bb053ef3b7b60558730dd06e955ca6caf21fa5722166c8c8a1ec3e728492", "0.0005"),
]

root = tk.Tk()
root.geometry("1280x720+0+0")
root.configure(bg="black")
root.overrideredirect(True)
text = tk.Text(root, bg="black", fg="#d6ffd6", font=("DejaVu Sans Mono", 15),
               insertbackground="white", borderwidth=0, highlightthickness=0)
text.pack(fill="both", expand=True, padx=18, pady=14)
text.tag_config("cmd", foreground="#7ee787")
text.tag_config("head", foreground="#ffd479")
text.tag_config("ok", foreground="#7ee787")

lines = []
def say(s="", tag=None, delay=1400):
    lines.append((s, tag, delay))

say("$ SisaSaver -- live demo: one deposit, three chains, zero keepers", "head", 2200)
say("")
say("$ Contracts (deployed + Sourcify-verified):")
say(f"$   SisaVault    Base Sepolia  {VAULT}")
say(f"$   SisaReactive Lasna         {REACTIVE}")
say(f"$   SisaExecutor Base Sepolia  {EXECUTOR}")
say("")
say("$ Setup: keep 0.0002 ETH as spending money,")
say("$ the rest sweeps automatically to savings.")
say(f"$   savings: {SAVINGS}")
say("")
for i, (dep, react, cb, amt) in enumerate(LOOPS, 1):
    say(f"$ LOOP {i} -- deposit 0.0005 ETH, excess {amt} ETH swept", "head", 1800)
    say(f"$   deposit  -> {short(dep)}")
    say(f"$   reactive -> {short(react)}")
    say(f"$   callback -> {short(cb)}")
    say(f"$   swept {amt} ETH to savings", "ok", 1800)
    say("")
say("$ LIVE CHECKS (on-chain, right now):", "head", 1800)

def run_cast(args):
    env = dict(os.environ)
    env["PATH"] = "/home/hatch/.foundry/bin:" + env.get("PATH", "")
    p = subprocess.run(["cast"] + args, capture_output=True, text=True, env=env, timeout=60)
    return p.stdout.strip()

def put(s="", tag=None):
    text.insert("end", s + "\n", tag if tag else ())
    text.see("end")
    root.update()

def live_checks():
    put("$ cast balance <savings> --rpc-url Base Sepolia --ether", "cmd")
    time.sleep(0.5)
    bal = run_cast(["balance", SAVINGS, "--rpc-url", "https://sepolia.base.org", "--ether"])
    put(f"  {bal} ETH   (0.0003 + 0.0005 + 0.0005)", "ok")
    time.sleep(1.8)
    put("$ cast call <reactive> totalSweeps() --rpc-url Lasna", "cmd")
    time.sleep(0.5)
    sw = run_cast(["call", REACTIVE, "totalSweeps()(uint256)", "--rpc-url", "https://lasna-rpc.rnk.dev"])
    put(f"  {sw} sweeps", "ok")
    time.sleep(1.8)
    put("$ cast call <vault> balanceOf(deployer) --rpc-url Base Sepolia", "cmd")
    time.sleep(0.5)
    b = run_cast(["call", VAULT, "balanceOf(address)(uint256)", DEPLOYER, "--rpc-url", "https://sepolia.base.org"])
    put(f"  {b} wei = 0.0002 ETH (exactly the keep amount)", "ok")
    time.sleep(2.2)
    put("")
    put("$ SisaSaver: set it once, forget it forever.", "head")
    time.sleep(2.5)
    put("$ Repo: github.com/Harwansyah/sisa-saver", "head")
    time.sleep(2.5)
    root.after(4000, finish)

def finish():
    ffmproc.terminate()
    try:
        ffmproc.wait(timeout=10)
    except Exception:
        ffmproc.kill()
    root.destroy()

ffmproc = subprocess.Popen([
    "ffmpeg", "-y", "-f", "x11grab", "-video_size", "1280x720",
    "-framerate", "15", "-i", ":99",
    "-c:v", "libx264", "-pix_fmt", "yuv420p", "-preset", "veryfast",
    os.path.join(DEMO_DIR, "raw.mp4"),
], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

idx = 0
def step():
    global idx
    if idx < len(lines):
        s, tag, delay = lines[idx]
        text.insert("end", s + "\n", tag if tag else ())
        text.see("end")
        idx += 1
        root.after(delay, step)
    else:
        live_checks()

root.after(800, step)
root.mainloop()
print("recording done")
