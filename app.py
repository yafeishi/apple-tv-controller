#!/usr/bin/env python3
"""
Apple TV Web Controller
A local web UI for controlling Apple TV devices on the same LAN.
"""
import asyncio
import concurrent.futures
import json
import logging
import os
import sys
import threading
from typing import Optional

from flask import Flask, render_template, jsonify, request, send_from_directory
from pyatv import connect, scan
from pyatv.const import Protocol, KeyboardFocusState, TouchAction
from pyatv.interface import AppleTV, RemoteControl, Playing
from pyatv.protocols.mrp import messages


def resource_root() -> str:
    """Return the directory that holds templates and static files."""
    override = os.getenv("ATV_RESOURCE_DIR")
    if override:
        return override
    if getattr(sys, "frozen", False):
        return getattr(sys, "_MEIPASS", os.path.dirname(sys.executable))
    return os.path.dirname(os.path.abspath(__file__))


def configure_logging() -> None:
    """Log to stderr and, when requested, to a file."""
    handlers: list[logging.Handler] = [logging.StreamHandler()]
    log_file = os.getenv("ATV_LOG_FILE")
    if log_file:
        log_dir = os.path.dirname(os.path.abspath(log_file))
        if log_dir:
            os.makedirs(log_dir, exist_ok=True)
        handlers.append(logging.FileHandler(log_file))
    logging.basicConfig(
        level=logging.INFO,
        format='%(asctime)s - %(levelname)s - %(message)s',
        handlers=handlers,
        force=True,
    )


RESOURCE_ROOT = resource_root()
configure_logging()
logger = logging.getLogger(__name__)

# 应用配置
app = Flask(
    __name__,
    template_folder=os.path.join(RESOURCE_ROOT, "templates"),
    static_folder=os.path.join(RESOURCE_ROOT, "static"),
)

# 配置文件路径
CONFIG_FILE = os.path.expanduser("~/.atv_config.json")
CREDENTIALS_FILE = os.path.expanduser("~/.atv_credentials.json")

# 全局变量
atv_device: Optional[AppleTV] = None
device_config = {}
connected = False


# ============ 工具函数 ============
def load_config():
    """加载配置"""
    global device_config
    if os.path.exists(CONFIG_FILE):
        try:
            with open(CONFIG_FILE, 'r') as f:
                device_config = json.load(f)
        except Exception as e:
            logger.error(f"加载配置失败: {e}")
    return device_config


def save_config(config):
    """保存配置"""
    global device_config
    try:
        with open(CONFIG_FILE, 'w') as f:
            json.dump(config, f, indent=2)
        os.chmod(CONFIG_FILE, 0o600)
        device_config = config
    except Exception as e:
        logger.error(f"保存配置失败: {e}")


def run_async(coro, timeout=15):
    """在持久 event loop 中运行异步函数"""
    return asyncio.run_coroutine_threadsafe(coro, _loop).result(timeout=timeout)


# 持久 event loop（在后台线程运行，保持 pyatv 连接活跃）
_loop = asyncio.new_event_loop()
_loop_thread = threading.Thread(target=_loop.run_forever, daemon=True)
_loop_thread.start()


# ============ 设备操作 ============
@app.route('/api/devices/scan', methods=['POST'])
def scan_devices():
    """扫描 Apple TV 设备"""
    async def do_scan():
        try:
            devices = await scan(loop=_loop, timeout=5)
            result = []
            for d in devices:
                if d.identifier:
                    result.append({
                        'name': d.name,
                        'address': str(d.address),  # 转换为字符串
                        'identifier': str(d.identifier),
                    })
            logger.info(f"扫描完成，发现 {len(result)} 台设备")
            return {'success': True, 'devices': result}
        except Exception as e:
            logger.error(f"扫描失败: {e}")
            return {'success': False, 'error': str(e)}

    result = run_async(do_scan())
    return jsonify(result)


@app.route('/api/devices/set', methods=['POST'])
def set_device():
    """设置要控制的设备"""
    global device_config
    data = request.json
    device_config = {
        'name': data.get('name'),
        'address': data.get('address'),
    }
    save_config(device_config)
    return jsonify({'success': True, 'device': device_config})


@app.route('/api/devices/current', methods=['GET'])
def get_current_device():
    """获取当前设备"""
    return jsonify({'success': True, 'device': device_config})


# ============ 连接管理 ============
async def _connect():
    """异步连接设备"""
    global atv_device, connected

    if not device_config.get('address'):
        return False, "No device selected"

    if atv_device:
        _disconnect()

    try:
        # 使用 hosts 参数定向扫描目标设备，更快更可靠
        target_addr = device_config['address']
        devices = await scan(loop=_loop, timeout=5, hosts=[target_addr])
        target = None
        for d in devices:
            if str(d.address) == target_addr:
                target = d
                logger.info(f"找到设备: {d.name} at {d.address}")
                break

        # 如果定向扫描未找到，回退到全网扫描
        if not target:
            logger.info("定向扫描未找到设备，尝试全网扫描...")
            devices = await scan(loop=_loop, timeout=5)
            for d in devices:
                if str(d.address) == target_addr:
                    target = d
                    logger.info(f"全网扫描找到设备: {d.name} at {d.address}")
                    break

        if not target:
            return False, "Device not found. Scan again."

        # 加载已保存的凭据并设置到对应服务上
        if os.path.exists(CREDENTIALS_FILE):
            try:
                with open(CREDENTIALS_FILE, 'r') as f:
                    creds_data = json.load(f)
                companion_creds = creds_data.get('companion_credentials')
                if companion_creds:
                    for s in target.services:
                        if s.protocol == Protocol.Companion:
                            s.credentials = companion_creds
                    logger.info("已加载 Companion 凭据")
            except Exception as e:
                logger.warning(f"加载凭据失败: {e}")

        # 连接 - 不指定协议，让 pyatv 自动连接所有可用协议（包括 Companion/MRP）
        logger.info(f"正在连接到 {target.name}...")
        atv_device = await connect(target, loop=_loop)
        connected = True
        logger.info(f"成功连接到 {target.name}")
        return True, "Connected"
    except Exception as e:
        logger.error(f"连接失败: {e}")
        import traceback
        logger.error(traceback.format_exc())
        connected = False
        return False, str(e)


def _disconnect():
    """断开连接"""
    global atv_device, connected
    if atv_device:
        try:
            atv_device.close()
        except:
            pass
    atv_device = None
    connected = False


@app.route('/api/connect', methods=['POST'])
def connect_device():
    """连接到 Apple TV"""
    async def do_connect():
        return await _connect()
    success, message = run_async(do_connect(), timeout=30)
    return jsonify({'success': success, 'message': message})


@app.route('/api/disconnect', methods=['POST'])
def disconnect_device():
    """断开连接"""
    _disconnect()
    return jsonify({'success': True})


@app.route('/api/status', methods=['GET'])
def get_status():
    """获取连接状态"""
    return jsonify({'connected': connected, 'device': device_config})


# ============ 播放控制 ============
def _control_action(action_func):
    """执行控制动作的包装器"""
    if not connected or not atv_device:
        return jsonify({'success': False, 'error': 'Not connected'})

    try:
        async def do_action():
            await action_func(atv_device.remote_control)
        run_async(do_action())
        return jsonify({'success': True})
    except Exception as e:
        logger.error(f"控制失败: {e}")
        import traceback
        logger.error(traceback.format_exc())
        return jsonify({'success': False, 'error': str(e)})


@app.route('/api/control/play_pause', methods=['POST'])
def play_pause():
    """播放/暂停"""
    return _control_action(lambda ctrl: ctrl.play_pause())


@app.route('/api/control/play', methods=['POST'])
def play():
    """播放"""
    return _control_action(lambda ctrl: ctrl.play())


@app.route('/api/control/pause', methods=['POST'])
def pause():
    """暂停"""
    return _control_action(lambda ctrl: ctrl.pause())


@app.route('/api/control/stop', methods=['POST'])
def stop():
    """停止"""
    return _control_action(lambda ctrl: ctrl.stop())


@app.route('/api/control/next', methods=['POST'])
def next_track():
    """下一个"""
    return _control_action(lambda ctrl: ctrl.next())


@app.route('/api/control/previous', methods=['POST'])
def previous_track():
    """上一个"""
    return _control_action(lambda ctrl: ctrl.previous())


@app.route('/api/control/skip_forward', methods=['POST'])
def skip_forward():
    """快进"""
    return _control_action(lambda ctrl: ctrl.skip_forward())


@app.route('/api/control/skip_backward', methods=['POST'])
def skip_backward():
    """快退"""
    return _control_action(lambda ctrl: ctrl.skip_backward())


# ============ 音量控制 ============
@app.route('/api/control/volume_up', methods=['POST'])
def volume_up():
    """音量+"""
    return _control_action(lambda ctrl: ctrl.volume_up())


@app.route('/api/control/volume_down', methods=['POST'])
def volume_down():
    """音量-"""
    return _control_action(lambda ctrl: ctrl.volume_down())


@app.route('/api/control/mute', methods=['POST'])
def mute():
    """静音 - 连续降低音量到最低"""
    if not connected or not atv_device:
        return jsonify({'success': False, 'error': 'Not connected'})
    try:
        async def do_mute():
            ctrl = atv_device.remote_control
            for _ in range(16):
                await ctrl.volume_down()
        run_async(do_mute())
        return jsonify({'success': True})
    except Exception as e:
        logger.error(f"静音失败: {e}")
        return jsonify({'success': False, 'error': str(e)})


# ============ 导航控制 ============
@app.route('/api/control/up', methods=['POST'])
def up():
    """向上"""
    return _control_action(lambda ctrl: ctrl.up())


@app.route('/api/control/down', methods=['POST'])
def down():
    """向下"""
    return _control_action(lambda ctrl: ctrl.down())


@app.route('/api/control/left', methods=['POST'])
def left():
    """向左"""
    return _control_action(lambda ctrl: ctrl.left())


@app.route('/api/control/right', methods=['POST'])
def right():
    """向右"""
    return _control_action(lambda ctrl: ctrl.right())


@app.route('/api/control/select', methods=['POST'])
def select():
    """选择"""
    return _control_action(lambda ctrl: ctrl.select())


@app.route('/api/control/menu', methods=['POST'])
def menu():
    """菜单"""
    return _control_action(lambda ctrl: ctrl.menu())


@app.route('/api/control/home', methods=['POST'])
def home():
    """主屏幕"""
    return _control_action(lambda ctrl: ctrl.home())


@app.route('/api/control/home_hold', methods=['POST'])
def home_hold():
    """长按主屏幕"""
    return _control_action(lambda ctrl: ctrl.home_hold())


@app.route('/api/control/control_center', methods=['POST'])
def control_center():
    """打开控制中心"""
    return _control_action(lambda ctrl: ctrl.control_center())


@app.route('/api/control/top_menu', methods=['POST'])
def top_menu():
    """打开顶部菜单"""
    return _control_action(lambda ctrl: ctrl.top_menu())


# ========== 底层 HID 按键 API ==========
@app.route('/api/control/hid_key', methods=['POST'])
def hid_key():
    """直接发送 HID 按键事件 (用于游戏控制)"""
    if not connected or not atv_device:
        return jsonify({'success': False, 'error': 'Not connected'})

    data = request.json
    key = data.get('key')  # up, down, left, right
    action = data.get('action', 'press')  # press, release

    # HID keycode 映射
    KEYCODE_MAP = {
        'up': (1, 0x8C),
        'down': (1, 0x8D),
        'left': (1, 0x8B),
        'right': (1, 0x8A),
    }

    keycode = KEYCODE_MAP.get(key)
    if not keycode:
        return jsonify({'success': False, 'error': f'Unknown key: {key}'})

    try:
        async def do_hid():
            # 直接访问 protocol 发送 HID 事件
            # 尝试多种协议
            if hasattr(atv_device, 'protocol'):
                protocol = atv_device.protocol
            else:
                # 尝试从 remote_control 获取 protocol
                protocol = atv_device.remote_control._protocol

            is_down = (action == 'press')
            await protocol.send(messages.send_hid_event(keycode[0], keycode[1], is_down))
            logger.info(f"HID {key} {'按下' if is_down else '释放'}")

        run_async(do_hid())
        return jsonify({'success': True})
    except Exception as e:
        logger.error(f"HID 按键失败: {e}")
        return jsonify({'success': False, 'error': str(e)})


@app.route('/api/control/swipe', methods=['POST'])
def swipe():
    """发送滑动事件（模拟触控板，用于贪吃蛇等游戏）"""
    if not connected or not atv_device:
        return jsonify({'success': False, 'error': 'Not connected'})

    data = request.json
    direction = data.get('direction')  # up, down, left, right
    distance = data.get('distance', 100)  # 滑动距离

    # 触控板坐标范围 0-1000，中心是 500,500
    # swipe(start_x, start_y, end_x, end_y) — 手指从起点滑到终点
    SWIPE_MAP = {
        'up': (500, 500 + distance, 500, 500 - distance),     # 手指从下往上划
        'down': (500, 500 - distance, 500, 500 + distance),   # 手指从上往下划
        'left': (500 + distance, 500, 500 - distance, 500),   # 手指从右往左划
        'right': (500 - distance, 500, 500 + distance, 500),  # 手指从左往右划
    }

    coords = SWIPE_MAP.get(direction)
    if not coords:
        return jsonify({'success': False, 'error': f'Unknown direction: {direction}'})

    try:
        async def do_swipe():
            await atv_device.touch.swipe(coords[0], coords[1], coords[2], coords[3], 50)
            logger.info(f"Swipe {direction}")

        run_async(do_swipe())
        return jsonify({'success': True})
    except Exception as e:
        logger.error(f"滑动失败: {e}")
        return jsonify({'success': False, 'error': str(e)})


@app.route('/api/control/touch', methods=['POST'])
def touch_action():
    """发送底层触控事件（Press/Hold/Release），用于赛车等需要持续触控的游戏"""
    if not connected or not atv_device:
        return jsonify({'success': False, 'error': 'Not connected'})

    data = request.json
    x = int(data.get('x', 500))
    y = int(data.get('y', 500))
    action = data.get('action', 'hold')

    ACTION_MAP = {
        'press': TouchAction.Press,
        'hold': TouchAction.Hold,
        'release': TouchAction.Release,
    }

    touch_mode = ACTION_MAP.get(action)
    if not touch_mode:
        return jsonify({'success': False, 'error': f'Unknown action: {action}'})

    try:
        run_async(atv_device.touch.action(x, y, touch_mode))
        return jsonify({'success': True})
    except Exception as e:
        logger.error(f"触控事件失败: {e}")
        return jsonify({'success': False, 'error': str(e)})


@app.route('/api/control/back', methods=['POST'])
def back():
    """返回"""
    return _control_action(lambda ctrl: ctrl.menu())


# ============ 播放信息 ============
@app.route('/api/playing', methods=['GET'])
def get_playing():
    """获取当前播放信息"""
    if not connected or not atv_device:
        return jsonify({'success': False, 'error': 'Not connected'})

    try:
        playing: Playing = run_async(atv_device.metadata.playing())
        if playing:
            return jsonify({
                'success': True,
                'playing': {
                    'app': playing.app_name,
                    'title': playing.title,
                    'artist': playing.artist,
                    'album': playing.album,
                    'type': str(playing.media_type),
                    'position': playing.position,
                    'duration': playing.duration,
                }
            })
        return jsonify({'success': True, 'playing': None})
    except Exception as e:
        return jsonify({'success': False, 'error': str(e)})


# ============ 键盘输入 ============
@app.route('/api/keyboard/status', methods=['GET'])
def keyboard_status():
    """获取键盘焦点状态"""
    if not connected or not atv_device:
        return jsonify({'success': False, 'error': 'Not connected'})

    try:
        # 优先用 text_focus_state
        state = atv_device.keyboard.text_focus_state
        focused = state == KeyboardFocusState.Focused

        # 如果 focus_state 报告未聚焦，用 text_get 补充检测
        # text_get 返回 None 表示无键盘，返回字符串表示键盘活跃
        if not focused:
            try:
                text = run_async(atv_device.keyboard.text_get())
                if text is not None:  # 返回字符串（包括空串）说明键盘活跃
                    focused = True
            except Exception:
                pass

        return jsonify({'success': True, 'focused': focused})
    except Exception as e:
        return jsonify({'success': False, 'error': str(e)})


@app.route('/api/keyboard/text', methods=['GET'])
def keyboard_get_text():
    """获取当前输入框文本"""
    if not connected or not atv_device:
        return jsonify({'success': False, 'error': 'Not connected'})

    try:
        text = run_async(atv_device.keyboard.text_get())
        return jsonify({'success': True, 'text': text})
    except Exception as e:
        return jsonify({'success': False, 'error': str(e)})


@app.route('/api/keyboard/text', methods=['POST'])
def keyboard_set_text():
    """设置输入框文本"""
    if not connected or not atv_device:
        return jsonify({'success': False, 'error': 'Not connected'})

    data = request.json
    action = data.get('action', 'set')
    text = data.get('text', '')

    try:
        if action == 'set':
            run_async(atv_device.keyboard.text_set(text))
        elif action == 'append':
            run_async(atv_device.keyboard.text_append(text))
        elif action == 'clear':
            run_async(atv_device.keyboard.text_clear())
        else:
            return jsonify({'success': False, 'error': f'Unknown action: {action}'})
        return jsonify({'success': True})
    except Exception as e:
        logger.error(f"键盘操作失败: {e}")
        return jsonify({'success': False, 'error': str(e)})


# ============ 前端路由 ============
@app.route('/')
def index():
    """主页"""
    return render_template('index.html')


@app.route('/favicon.ico')
def favicon():
    """兼容请求根路径 favicon.ico"""
    return send_from_directory(app.static_folder, 'favicon-32.png')


# ============ 启动 ============
if __name__ == '__main__':
    # 加载已保存的配置
    load_config()

    # 启动服务器
    host = os.getenv('ATV_HOST', '127.0.0.1')
    port = int(os.getenv('ATV_PORT', '5678'))
    logger.info(f"Starting server: http://{host}:{port}")
    if host not in {'127.0.0.1', 'localhost', '::1'}:
        logger.warning("Listening on a non-loopback address with no built-in auth. Use only on a trusted LAN.")
    app.run(host=host, port=port, debug=False, threaded=True)
