# Hermes Agent (official image) + nesquena/hermes-webui layered on top.
# The s6 supervision tree of the base image keeps running the gateway + opencode server;
# the WebUI server becomes the container's main process.
FROM nousresearch/hermes-agent:latest

USER root

# WebUI source (code only, no build step) into its own dir
RUN git clone --depth 1 https://github.com/nesquena/hermes-webui.git /opt/webui

# Install WebUI deps into the SAME venv that has hermes installed,
# so the WebUI can run the agent in-process. (uv, not pip — the image venv has no pip)
# shortcut: uv path version-pinned — nếu pull image hermes mới mà build lỗi, tra đường dẫn uv thật
# trong image (find /opt/hermes/tools -maxdepth 2 -name uv) rồi sửa dòng dưới.
RUN /opt/hermes/tools/uv-0.13.5-linux-x64/uv pip install --python /opt/hermes/.venv/bin/python --no-cache -r /opt/webui/requirements.txt

# Main process = WebUI server; s6 in the base image supervises the gateway.
ENV HERMES_WEBUI_AGENT_DIR=/opt/hermes

# OpenCode CLI (v2) — binary vào /usr/local/bin để mọi user chạy được
RUN curl -fsSL https://opencode.ai/v2/install | bash -s -- --no-modify-path \
    && mv ~/.opencode/bin/opencode /usr/local/bin/opencode \
    && opencode --version

CMD ["/opt/hermes/.venv/bin/python", "/opt/webui/server.py"]
