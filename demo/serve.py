from http.server import ThreadingHTTPServer, SimpleHTTPRequestHandler
import os, webbrowser
os.chdir(os.path.dirname(os.path.abspath(__file__)))
with ThreadingHTTPServer(('127.0.0.1',0),SimpleHTTPRequestHandler) as server:
    url='http://127.0.0.1:%d/'%server.server_port
    print('Open in Chrome or Edge',url,flush=True)
    webbrowser.open(url)
    server.serve_forever()
