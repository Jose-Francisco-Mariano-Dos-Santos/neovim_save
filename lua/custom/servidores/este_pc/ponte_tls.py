#!/usr/bin/env python3
# PONTE TLS → SSH (usada por este_pc/ponte_tls.lua, <leader>kh → Acesso de outra rede)
# O túnel tls@ do pinggy.io NÃO decifra o TLS: só repassa. Esta ponte escuta em
# 127.0.0.1 (só local), decifra o TLS do `openssl s_client` do outro computador
# e entrega os bytes ao sshd. Assim tudo passa só pela porta 443.
# Uso: ponte_tls.py <cert.pem> <chave.pem> [porta_sshd=22]
# Imprime "PORTA <n>" quando estiver pronta.
import socket
import ssl
import sys
import threading

cert, key = sys.argv[1], sys.argv[2]
dest = int(sys.argv[3]) if len(sys.argv) > 3 else 22

ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
ctx.minimum_version = ssl.TLSVersion.TLSv1_2
ctx.load_cert_chain(cert, key)

srv = socket.socket()
srv.bind(("127.0.0.1", 0))
srv.listen(16)
print("PORTA", srv.getsockname()[1], flush=True)


def pipe(a, b):
    try:
        while True:
            d = a.recv(65536)
            if not d:
                break
            b.sendall(d)
    except OSError:
        pass
    for s in (a, b):
        try:
            s.shutdown(socket.SHUT_RDWR)
        except OSError:
            pass


def handle(raw):
    try:
        raw.settimeout(15)
        t = ctx.wrap_socket(raw, server_side=True)
        t.settimeout(None)
        s = socket.create_connection(("127.0.0.1", dest))
    except (OSError, ssl.SSLError):
        raw.close()
        return
    threading.Thread(target=pipe, args=(t, s), daemon=True).start()
    pipe(s, t)
    t.close()
    s.close()


while True:
    c, _ = srv.accept()
    threading.Thread(target=handle, args=(c,), daemon=True).start()
