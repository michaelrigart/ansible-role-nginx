ARG IMAGE
FROM ${IMAGE}
RUN apt-get update \
  && apt-get install --yes --no-install-recommends ca-certificates python3-venv systemd systemd-sysv
COPY requirements.txt /tmp/requirements.txt
RUN python3 -m venv /opt/ansible \
  && /opt/ansible/bin/pip install --no-cache-dir --requirement /tmp/requirements.txt
CMD ["/sbin/init"]
