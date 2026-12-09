#!/usr/bin/env python3
"""Cut the two half-speed Studio takes (A: 0-6.7 s, B: 6.2-15.4 s timeline) into the 15 s 1080p preview."""
import subprocess, re, sys, os
FF = "/opt/homebrew/bin/"
SPEED = 0.5
def marker(v):
    r = subprocess.run([FF+"ffmpeg","-v","info","-i",v,"-vf","signalstats,metadata=print:key=lavfi.signalstats.YAVG","-an","-f","null","-"],capture_output=True,text=True)
    ts=None; white=[]
    for line in r.stderr.splitlines():
        m=re.search(r"pts_time:([\d.]+)",line)
        if m: ts=float(m.group(1))
        m=re.search(r"YAVG=([\d.]+)",line)
        if m and ts is not None and float(m.group(1))>200: white.append(ts)
    return max(white)+1/30
def cut(A,B,out,b_from=6.2):
    sa=marker(A)+0.4; sb=marker(B)+0.4+(6.4-b_from)/SPEED
    fc=(f"[0:v]trim=start={sa:.3f}:duration={6.4/SPEED:.3f},setpts=(PTS-STARTPTS)*{SPEED}[a];"
        f"[1:v]trim=start={sb:.3f}:duration={8.6/SPEED:.3f},setpts=(PTS-STARTPTS)*{SPEED}[b];"
        "[a][b]concat=n=2:v=1:a=0,fps=30,scale=1920:-2:flags=lanczos,unsharp=5:5:0.4,pad=1920:1080:(ow-iw)/2:(oh-ih)/2:black,format=yuv420p[v]")
    r=subprocess.run([FF+"ffmpeg","-y","-v","error","-i",A,"-i",B,"-filter_complex",fc,"-map","[v]","-an","-c:v","libx264","-crf","15","-preset","slow","-movflags","+faststart",out],capture_output=True,text=True)
    return r.stderr
if __name__=="__main__":
    print(cut(sys.argv[1],sys.argv[2],sys.argv[3]))
