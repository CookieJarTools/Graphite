#!/usr/bin/env python3
# Opens the person's keyring at sign-in (session.sh), so that apps' saved sign-ins are there
# and nothing asks for a keyring password, whether they signed in with the PIN or the password.
#
# The keyring is locked with a key of its own, kept beside it, rather than having no password:
# a keyring with no password is kept as plain text, and gnome-keyring writes a saved sign-in
# that runs over several lines (Proton VPN's) as it is, leaving a file it can't read back.
# Apps then find no keyring, make a new one and ask for a password for it at every sign-in.
#
# A keyring left as plain text from before is mended first (a sign-in over several lines is
# written as one line again), then locked with the key.

import base64
import os
import re
import socket
import struct
import sys

OP_UNLOCK, OP_CHANGE = 1, 2
RESULT_OK = 0

keyrings = os.path.expanduser("~/.local/share/keyrings")
login = os.path.join(keyrings, "login.keyring")
key_file = os.path.join(keyrings, "graphite.key")

FIELDS = {"item-type", "display-name", "secret", "binary-secret", "mtime", "ctime",
          "name", "type", "value", "lock-on-idle", "lock-after", "lock-timeout"}
SECTION = re.compile(r"^\[(keyring|\d+|\d+:attribute\d+)\]$")


def read_key():
	if not os.path.exists(key_file):
		fd = os.open(key_file, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
		with os.fdopen(fd, "w") as f:
			f.write(base64.b64encode(os.urandom(32)).decode())
	with open(key_file) as f:
		return f.read().strip()


def escape(value):
	value = value.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t")
	return "\\s" + value[1:] if value.startswith(" ") else value


def secret_line(lines):
	# A secret on one line is left as gnome-keyring wrote it.
	return "secret=" + (lines[0] if len(lines) == 1 else escape("\n".join(lines)))


def mend(text):
	# Joins a secret that runs over several lines back into one, as GKeyFile reads it.
	out, secret = [], None
	for line in text.split("\n"):
		name, eq, _ = line.partition("=")
		ends_secret = SECTION.match(line) or (eq and name in ("mtime", "ctime"))
		if secret is not None and not ends_secret:
			secret.append(line)
			continue
		if secret is not None:
			out.append(secret_line(secret))
			secret = None
		if eq and name == "secret":
			secret = [line[len("secret="):]]
		elif SECTION.match(line) or not line.strip() or (eq and name in FIELDS):
			out.append(line)
		else:
			raise ValueError("a line the keyring doesn't use")
	if secret is not None:
		out.append(secret_line(secret))
	return "\n".join(out)


def control(op, *strings):
	body = struct.pack(">I", op)
	for s in strings:
		data = s.encode()
		body += struct.pack(">I", len(data)) + data
	packet = struct.pack(">I", len(body) + 4) + body
	path = os.path.join(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}"), "keyring", "control")
	with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as sock:
		sock.settimeout(20)
		sock.connect(path)
		sock.sendall(b"\0" + packet)
		reply = b""
		while len(reply) < 8:
			chunk = sock.recv(8 - len(reply))
			if not chunk:
				break
			reply += chunk
	return len(reply) == 8 and struct.unpack(">II", reply)[1] == RESULT_OK


def main():
	if not os.path.exists(login):
		return 0
	key = read_key()
	with open(login, "rb") as f:
		plain = f.read(9) == b"[keyring]"
	if not plain:
		return 0 if control(OP_UNLOCK, key) else 1

	with open(login, encoding="utf-8", errors="surrogateescape") as f:
		text = f.read()
	mended = mend(text)
	if mended != text:
		with open(login + ".before-mending", "w", encoding="utf-8", errors="surrogateescape") as f:
			f.write(text)
		os.chmod(login + ".before-mending", 0o600)
		tmp = login + ".tmp"
		fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
		with os.fdopen(fd, "w", encoding="utf-8", errors="surrogateescape") as f:
			f.write(mended)
		os.replace(tmp, login)
	return 0 if control(OP_CHANGE, "", key) else 1


if __name__ == "__main__":
	sys.exit(main())
