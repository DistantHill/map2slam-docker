FROM osrf/ros:humble-desktop

ENV DEBIAN_FRONTEND=noninteractive \
    RMW_IMPLEMENTATION=rmw_cyclonedds_cpp \
    DISPLAY=:1

# 1. Gazebo Fortress + Nav2 + slam_toolbox + CycloneDDS + Foxglove + VNC/noVNC + SSH/tmux
RUN apt-get update && apt-get install -y --no-install-recommends \
    ros-humble-ros-gz \
    ros-humble-navigation2 \
    ros-humble-nav2-bringup \
    ros-humble-slam-toolbox \
    ros-humble-rmw-cyclonedds-cpp \
    ros-humble-foxglove-bridge \
    tigervnc-standalone-server fluxbox novnc websockify x11-utils xterm mesa-utils \
    openssh-server tmux vim git curl wget python3-pip \
    && rm -rf /var/lib/apt/lists/* \
    && mkdir -p /var/run/sshd

# 2. VNC/noVNC one-click helper script
RUN cat << 'EOF' > /usr/local/bin/start_vnc.sh
#!/usr/bin/env bash
set -euo pipefail
VNC_PORT="${VNC_PORT:-5901}"
NOVNC_PORT="${NOVNC_PORT:-6080}"
GEOMETRY="${GEOMETRY:-1920x1080}"
vncserver -kill :1 >/dev/null 2>&1 || true
mkdir -p ~/.vnc
printf '#!/bin/sh\nunset SESSION_MANAGER\nunset DBUS_SESSION_BUS_ADDRESS\nexec fluxbox &\n' > ~/.vnc/xstartup
chmod +x ~/.vnc/xstartup
vncserver :1 -geometry "$GEOMETRY" -depth 24 -localhost no -SecurityTypes None
nohup websockify --web=/usr/share/novnc/ "$NOVNC_PORT" "localhost:$VNC_PORT" >/tmp/novnc.log 2>&1 &
echo "VNC running on :1 (port $VNC_PORT), noVNC running on http://0.0.0.0:$NOVNC_PORT/vnc.html"
EOF
RUN chmod +x /usr/local/bin/start_vnc.sh

RUN echo "source /opt/ros/humble/setup.bash" >> /root/.bashrc \
    && echo "export RMW_IMPLEMENTATION=rmw_cyclonedds_cpp" >> /root/.bashrc

WORKDIR /root
CMD ["/bin/bash"]
