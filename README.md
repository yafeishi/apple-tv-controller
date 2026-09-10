# Apple TV Web Controller

A local web remote for Apple TV on macOS, built on [pyatv](https://github.com/postlund/pyatv). It stays on your LAN. No cloud, no account.

![Apple TV Web Controller](docs/screenshot.png)

## Features

- Scan, select, connect, and reconnect to Apple TV devices
- Play, pause, stop, skip, and seek
- Volume, mute, D-pad, Menu, Home, and Back
- Browser text input when the TV keyboard is focused
- Responsive web UI, including phone and tablet browsers

## Requirements

- macOS 13+
- Python 3.11+
- Mac and Apple TV on the same local network

## Quick start

```bash
git clone https://github.com/yafeishi/apple-tv-controller.git
cd apple-tv-controller
python3 -m venv venv
venv/bin/pip install -r requirements.txt
./run.sh
```

Open <http://localhost:5678>, click **Scan**, select the Apple TV, then **Connect**. The first connection may ask you to confirm pairing on the TV.

Run it in the background and write logs to the user log directory:

```bash
./start.sh
tail -f ~/Library/Logs/apple-tv-controller/app.log
```

You can also double-click `ATVController.command` to start the server and open a browser.

## Configuration

| Variable | Default | Meaning |
| --- | --- | --- |
| `ATV_HOST` | `127.0.0.1` | Address the web server binds to |
| `ATV_PORT` | `5678` | Web server port |
| `PYTHON_BIN` | `python3` or local `venv` | Python used to start the app |
| `ATV_LOG_FILE` | user log directory | Log path used by `start.sh` |

### Use from a phone or tablet

The server only accepts local connections by default. On a trusted private network:

```bash
ATV_HOST=0.0.0.0 ./start.sh
```

Then open `http://<Mac LAN IP>:5678`. This project has no login. Do not do this on public Wi-Fi, and do not forward the port to the internet.

## Start at login

```bash
./install-launch-agent.sh
```

The install script generates a user LaunchAgent from the current project path. Uninstall:

```bash
./uninstall-launch-agent.sh
```

## Local data

- `~/.atv_config.json`: selected device
- `~/.atv_credentials.json`: pairing credentials, if created
- `~/Library/Logs/apple-tv-controller/`: runtime logs

These files are not part of the repository. Treat pairing credentials as a password. Do not commit them or paste them into an issue.

## Tests

```bash
venv/bin/python -m unittest test_app.py
```

The tests cover the home page and status API. They do not need a real Apple TV.

## Security

The server listens on localhost by default, does not enable broad CORS, and warns if it binds to a non-loopback address. See `SECURITY.md`.

## License

MIT. See `LICENSE`.
