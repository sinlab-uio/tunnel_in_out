# Rebuilding GStreamer

With updated versions of the NVenc API, test programs that use the GPU to reduce 
latency become outdated. This rebuilding guide was introduced when the old test 
scripts stopped working after upgrading to CUDA 13.5.

This is not straightforwawrd at all because the Ubuntu 24.04 default desktop and 
probably other Linux desktops relay on a particular GStreamer version. Just 
overwriting doesn't work, we must install the required GStreamer version in a 
secondary location. This document uses $HOME/install.

Of course, Ubuntu 24.04 default python tools are also insufficient to build the 
latest GStreamer build environment, and also those cannot simply be replaced by 
updated versions. So that is another step that we have to do before actually 
compiling GStreamer. Lastly, there is an extensive number of dependencies for our 
use case.

# Testing is GStreamer modules are (still) working

To find out if GStreamer modules exist, use `gst-inspect-1.0`, like this:
```
gst-inspect-1.0 --version
gst-inspect-1.0 nvcodec
```

# Steps towards building GStreamer

## Verify library for NVenc use is present

Check that the driver pieces nvcodec loads are present (driver 580+ for CUDA 13). 
There's no point building this if we cannot link it to the *shared* library. Note 
that /usr/local/cuda is a link to distribution-managed alternatives. At runtime, it 
should better point to the intended version of CUDA.

```
ldconfig -p | grep -E 'libcuda.so.1|libnvidia-encode.so.1'
ls /usr/local/cuda/lib64/libnvrtc.so*
```

## Install useful APT packages

```
sudo apt install build-essential git pkg-config flex bison nasm python3-venv \
    libglib2.0-dev libgudev-1.0-dev \
    libv4l-dev libjpeg-dev libx11-dev libdrm-dev \
    x264 x265 \
    liborc-0.4-dev liborc-0.4-dev-bin
```

## Install an updated Meson and Ninja

When we use pipx to install Ubuntu 24.04's meson (1.3.x), we find out that it is too 
old for GStreamer 1.28, so we must install a private one using a dedicated Python 
environment in $HOME.

```
python3 -m venv ~/Install/venv-meson
~/Install/venv-meson/bin/pip install meson ninja
export PATH=~/Install/venv-meson/bin:$PATH
```

## Fetch GStreamer from source

Check out GStreamer from its current home and select the latest release. At the time 
of this writing, that 1.28.4.

```
mkdir -p ~/GIT
cd ~/GIT
git clone https://gitlab.freedesktop.org/gstreamer/gstreamer.git
cd gstreamer
git tag -l '1.28.*'
git checkout 1.28.4
```

## Configure GStreamer

A lot of GStreamer features can be switched on and off. I chose to make the things I 
need explicit and to let autodetect pick up all kinds of other stuff.

```
meson setup build \
  --prefix=$HOME/Install/gstreamer \
  --libdir=lib \
  --buildtype=release \
  -Dauto_features=disabled \
  -Dbase=enabled -Dgood=enabled -Dbad=enabled -Dugly=disabled -Dlibav=disabled \
  -Dgst-plugins-base:app=enabled \
  -Dgst-plugins-base:videoconvertscale=enabled \
  -Dgst-plugins-base:videotestsrc=enabled \
  -Dgst-plugins-base:playback=enabled \
  -Dgst-plugins-base:typefind=enabled \
  -Dgst-plugins-base:x11=enabled -Dgst-plugins-base:xvideo=disabled \
  -Dgst-plugins-good:v4l2=enabled -Dgst-plugins-good:v4l2-gudev=enabled \
  -Dgst-plugins-good:rtp=enabled  -Dgst-plugins-good:rtpmanager=enabled \
  -Dgst-plugins-good:udp=enabled \
  -Dgst-plugins-good:jpeg=enabled \
  -Dgst-plugins-good:autodetect=enabled \
  -Dgst-plugins-bad:nvcodec=enabled \
  -Dgst-plugins-bad:videoparsers=enabled \
  -Dgst-plugins-bad:gl=disabled \
  -Dtools=enabled -Dtests=disabled -Dexamples=disabled -Ddoc=disabled \
  -Dintrospection=disabled -Dpython=disabled -Drs=disabled
```

`--libdir=lib` prevents Meson from messing up system and local libraries. If Meson 
rejects an option name, check `meson configure build | grep <name>`, since names 
sometimes change between releases. At the end of the run, check the summary to 
confirm nvcodec, x264 and RTO are actually enabled. If they are not, you are 
probably missing prerequisites (meaning that this guide is probably incompleter).

If something goes wrong, you can reset and restart the configuration:
```
meson setup --wipe build --prefix=$HOME/Install/gstreamer --libdir=lib [everything else]
```


## Build and install

```
ninja -C build
ninja -C build install
```

## Maintain environment settings to use this GStreamer

Here: store an environment file `$HOME/Install/gstreamer/gst-env.sh` and source it before 
using the GStreamer in `$HOME/Install/gstreamer/`:

```
export GST_PREFIX=$HOME/Install/gstreamer
export PATH=$GST_PREFIX/bin:$PATH
export LD_LIBRARY_PATH=$GST_PREFIX/lib:/usr/local/cuda/lib64:$LD_LIBRARY_PATH
export PKG_CONFIG_PATH=$GST_PREFIX/lib/pkgconfig:$PKG_CONFIG_PATH
export GST_PLUGIN_SYSTEM_PATH_1_0=$GST_PREFIX/lib/gstreamer-1.0
export GST_PLUGIN_PATH_1_0=
export GST_PLUGIN_SCANNER_1_0=$GST_PREFIX/libexec/gstreamer-1.0/gst-plugin-scanner
export GST_REGISTRY_1_0=$HOME/.cache/gstreamer-1.0/registry-local.bin
```

GST_PLUGIN_SYSTEM_PATH_1_0 prevents the plugin path from picking up the Ubuntu 
default GStreamer's plugins. GST_REGISTRY_1_0 makes sure that we cache only our 
plugins in our, the system GStreamer hopefully does this elsewere. Now, to use this 
environment, source it with `.` or `source` depending on your shell:

```
source ~/Install/gst-env.sh
```

Check that you are actually seeing the right version, and the required plugins. The 
version should be 1.28.x, and nvcodec should also find nvh264enc, cudaupload and 
cudaconvert.

```
gst-inspect-1.0 --version
gst-inspect-1.0 nvcodec | head -30
```

If you see a "libnvrtc.so was not found" warning, CUDA 13 only installs a versioned 
name like libnvrtc.so.13. Either install the cuda-nvrtc-dev-13-* package, which 
provides the unversioned symlink, or check that /usr/local/cuda/lib64 is on 
LD_LIBRARY_PATH. After any change, delete the registry file listed above.


