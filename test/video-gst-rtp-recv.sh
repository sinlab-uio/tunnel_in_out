#!/bin/bash

PORT="${1:-5004}"

echo "================================================================================"
echo "= Receiving RTP on port ${PORT}"
echo "================================================================================"

# Play back from RTP

gst-launch-1.0 -v udpsrc port=${PORT} caps='"application/x-rtp, media=(string)video, clock-rate=(int)90000, encoding-name=(string)H264, payload=(int)96"' ! rtph264depay ! decodebin ! videoconvert ! autovideosink

exit

# Proposal from Claude with RTCP reports:
gst-launch-1.0 -v \
  rtpbin name=rtpbin latency=200 do-lost=true drop-on-latency=false \
  udpsrc port=6654 buffer-size=4194304 caps="application/x-rtp, media=video, clock-rate=90000, encoding-name=H264, payload=96" ! \
    rtpbin.recv_rtp_sink_0 \
  rtpbin. ! \
    rtph264depay ! \
    avdec_h264 thread-type=auto max-threads=0 output-corrupt=false ! \
    videoconvert ! \
    fpsdisplaysink sync=false text-overlay=true signal-fps-measurements=true \
  udpsrc port=6655 ! rtpbin.recv_rtcp_sink_0 \
  rtpbin.send_rtcp_src_0 ! udpsink host=SENDER_IP port=6659 sync=false async=false
