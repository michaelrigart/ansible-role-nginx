ARG IMAGE
FROM ${IMAGE}
RUN apt-get update \
  && apt-get install --yes --no-install-recommends ca-certificates python3-venv systemd systemd-sysv
RUN test -x /bin/kill \
  || { printf '#!/bin/sh\nkill "$@"\n' >/bin/kill && chmod 755 /bin/kill; }
COPY requirements.txt /tmp/requirements.txt
RUN python3 -m venv /opt/ansible \
  && /opt/ansible/bin/pip install --no-cache-dir --constraint /tmp/requirements.txt ansible-core
CMD ["/sbin/init"]
