FROM debian:trixie-slim
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates clamav clamav-freshclam python3 \
 && sed -i '/^[[:space:]]*NotifyClamd[[:space:]]/d' /etc/clamav/freshclam.conf \
 && rm -rf /var/lib/apt/lists/*
COPY worker.py /opt/jcstudio/worker.py
USER clamav
CMD ["python3", "-B", "/opt/jcstudio/worker.py"]
