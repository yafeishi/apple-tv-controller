# Apple TV Web Controller

一个运行在 macOS 上的本地 Web 遥控器，通过 `pyatv` 发现并控制同一局域网内的 Apple TV。

## 功能

- 设备扫描、选择、连接和重连
- 播放、暂停、停止、上/下一首与快进快退
- 音量、静音、方向键、菜单、主屏幕和返回
- 浏览器文本输入
- 响应式 Web 界面

## 环境要求

- macOS 13+
- Python 3.11+
- Mac 与 Apple TV 位于同一局域网

## 快速开始

```bash
git clone <your-repository-url>
cd apple-tv-controller
python3 -m venv venv
venv/bin/pip install -r requirements.txt
./run.sh
```

打开 <http://localhost:5678>，点击“扫描设备”，选择 Apple TV 后连接。首次连接可能需要在电视上确认配对。

后台启动并写入用户日志目录：

```bash
./start.sh
tail -f ~/Library/Logs/apple-tv-controller/app.log
```

也可以双击 `ATVController.command` 启动并打开浏览器。

## 配置

| 环境变量 | 默认值 | 说明 |
| --- | --- | --- |
| `ATV_HOST` | `127.0.0.1` | Web 服务监听地址 |
| `ATV_PORT` | `5678` | Web 服务端口 |
| `PYTHON_BIN` | `python3` 或本地 `venv` | 启动使用的 Python |
| `ATV_LOG_FILE` | 用户日志目录 | `start.sh` 的日志位置 |

### 从手机或平板访问

服务默认只允许本机访问。如果确实需要在可信局域网内使用：

```bash
ATV_HOST=0.0.0.0 ./start.sh
```

然后访问 `http://<Mac 的局域网 IP>:5678`。本项目没有登录验证，不要在公共 Wi-Fi 上这样运行，也不要把端口映射到公网。

## 登录后自动运行

```bash
./install-launch-agent.sh
```

安装脚本会按当前项目路径生成用户级 LaunchAgent。卸载：

```bash
./uninstall-launch-agent.sh
```

## 本地数据

- `~/.atv_config.json`：选择的设备
- `~/.atv_credentials.json`：配对凭据（如已生成）
- `~/Library/Logs/apple-tv-controller/`：运行日志

这些文件不属于仓库内容。配对凭据应按密码处理，不要提交或粘贴到 Issue。

## 测试

```bash
venv/bin/python -m unittest test_app.py
```

该测试验证首页和状态接口，不需要连接真实 Apple TV。

## 安全边界

服务默认仅监听本机、没有启用宽泛跨域访问，并会提示非本机监听风险。更多说明见 `SECURITY.md`。

## 许可证

MIT，详见 `LICENSE`。
