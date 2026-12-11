"""通过本机 Codex 的 stdio 接口获取模型目录。"""
import json
import os
import signal
import subprocess
import sys
import tempfile

from summarize import resolve_codex


def list_models(codex):
    def timeout(*_):
        raise TimeoutError("读取模型超时，请刷新重试")

    with tempfile.TemporaryDirectory(prefix="finder-catalog-") as work:
        server = subprocess.Popen([codex, "app-server"], cwd=work, stdin=subprocess.PIPE,
                                  stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True,
                                  start_new_session=True)

        def send(message):
            server.stdin.write(json.dumps(message) + "\n")
            server.stdin.flush()

        def request(sequence, method, params):
            send({"id": sequence, "method": method, "params": params})
            for line in server.stdout:
                reply = json.loads(line)
                if reply.get("id") == sequence and "method" not in reply:
                    if "error" in reply:
                        error = reply["error"]
                        message = str(error.get("message", "")).lower()
                        if error.get("code") == -32601:
                            raise ValueError("当前 Codex CLI 缺少模型列表接口，请更新 CLI")
                        if any(word in message for word in ("unauthorized", "not logged in", "authentication", "401")):
                            raise ValueError("Codex 登录失效，请在终端运行 codex login 后重试")
                        raise ValueError("Codex 拒绝了模型目录请求，请检查当前服务商和 CLI 配置")
                    return reply["result"]
            if server.poll() == 127:
                raise ValueError("Codex 启动失败，请选择终端 command -v codex 返回的入口并检查 Node 安装")
            raise ValueError("Codex 服务提前退出，请检查该 CLI 路径能否运行 codex app-server")

        signal.signal(signal.SIGALRM, timeout)
        signal.alarm(25)
        try:
            request(1, "initialize", {"clientInfo": {"name": "finder_llm", "version": "0.1"}})
            send({"method": "initialized"})
            result = {}
            cursors = set()
            params = {}
            sequence = 2
            while True:
                page = request(sequence, "model/list", params)
                for entry in page["data"]:
                    if not entry.get("hidden") and entry.get("model"):
                        result[entry["model"]] = entry.get("displayName") or entry["model"]
                cursor = page.get("nextCursor")
                if not cursor:
                    return [{"id": key, "name": value} for key, value in result.items()]
                if cursor in cursors:
                    raise ValueError("模型列表分页异常，请刷新重试")
                cursors.add(cursor)
                params = {"cursor": cursor}
                sequence += 1
        finally:
            signal.alarm(0)
            if server.poll() is None:
                try:
                    os.killpg(server.pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass
            server.wait()


if __name__ == "__main__":
    try:
        binary = resolve_codex(sys.argv[2])
        if sys.argv[1] == "path":
            print(binary)
        else:
            print(json.dumps(list_models(binary)))
    except (ValueError, TimeoutError) as error:
        print(str(error))
        sys.exit(1)
    except (OSError, KeyError, TypeError):
        print("无法读取 Codex 模型目录，请检查 CLI 路径并重试")
        sys.exit(1)
