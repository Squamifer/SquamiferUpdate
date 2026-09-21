# Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import http.server, pathlib, sys
root = pathlib.Path(sys.argv[1])
class Handler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs): super().__init__(*args, directory=str(root / 'Feed'), **kwargs)
    def log_message(self, *args): pass
    def do_GET(self):
        if (root / 'scenario').read_text().strip() == 'interrupted' and self.path.endswith('.zip'):
            self.send_response(200); self.send_header('Content-Length', '1000000'); self.end_headers()
            self.wfile.write(b'interrupted'); self.close_connection = True
        else: super().do_GET()
server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Handler)
(root / 'port').write_text(str(server.server_port))
server.serve_forever()
