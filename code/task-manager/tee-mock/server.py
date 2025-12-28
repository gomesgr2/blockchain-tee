import socket
import os

PORT = int(os.environ.get('LISTEN_PORT', '9090'))

with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
    s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    s.bind(('0.0.0.0', PORT))
    s.listen()
    print(f"TEE mock listening on 0.0.0.0:{PORT}")
    while True:
        conn, addr = s.accept()
        with conn:
            print('Connected by', addr)
            data = b''
            while True:
                chunk = conn.recv(4096)
                if not chunk:
                    break
                data += chunk
                if b'#END_OF_TRANSMISSION#' in data:
                    break
            # simulate processing
            conn.sendall(b'OK')
            print('Processed job from', addr)
