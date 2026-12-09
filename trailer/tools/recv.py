
import http.server, os, sys
ROOT=os.path.realpath(sys.argv[1])
class H(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        n=int(self.headers.get("Content-Length","0")); body=self.rfile.read(n)
        p=os.path.realpath(os.path.join(ROOT,self.path.lstrip("/")))
        if not p.startswith(ROOT+os.sep) or n>2_000_000:
            self.send_response(403); self.end_headers(); return
        os.makedirs(os.path.dirname(p),exist_ok=True)
        open(p,"wb").write(body)
        self.send_response(200); self.end_headers(); self.wfile.write(str(n).encode())
    def log_message(self,*a): pass
http.server.HTTPServer(("127.0.0.1",8766),H).serve_forever()
