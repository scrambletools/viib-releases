# Runs in a clean container: sh linux-inside.sh KIND FILE, with KIND as package, archive or script
set -eu
kind=$1
file=/files/$2
export DEBIAN_FRONTEND=noninteractive HOME=/root

if command -v apt-get > /dev/null; then
    refresh() { apt-get update -qq; }
    install() { apt-get install -y -qq --no-install-recommends "$@"; }
    remove() { apt-get purge -y -qq viib; }
    needs="libvulkan1 libwayland-client0 libx11-6 libx11-xcb1 libxcb1 libxcursor1 libxi6 libxkbcommon0 libxkbcommon-x11-0"
    screen="mesa-vulkan-drivers xvfb x11-utils imagemagick"
    fetching="curl ca-certificates"
elif command -v dnf > /dev/null; then
    refresh() { :; }
    install() { dnf install -y -q --setopt=install_weak_deps=False "$@"; }
    remove() { dnf remove -y -q viib; }
    needs="libX11 libX11-xcb libXcursor libXi libwayland-client libxcb libxkbcommon libxkbcommon-x11 vulkan-loader tar gzip"
    screen="mesa-vulkan-drivers xorg-x11-server-Xvfb xwininfo ImageMagick"
    fetching="curl tar gzip"
else
    refresh() { pacman -Syu --noconfirm --noprogressbar > /dev/null; }
    install() {
        case "$1" in
            /*) pacman -U --noconfirm --noprogressbar "$@" ;;
            *) pacman -S --needed --noconfirm --noprogressbar "$@" ;;
        esac
    }
    remove() { pacman -Rns --noconfirm viib; }
    needs="libx11 libxcb libxcursor libxi libxkbcommon libxkbcommon-x11 vulkan-icd-loader wayland"
    screen="vulkan-swrast xorg-server-xvfb xorg-xwininfo imagemagick"
    fetching="curl tar gzip"
fi

starts() {
    echo "== the viib command runs"
    "$1/viib" --version
    echo "== the app opens and draws"
    # shellcheck disable=SC2086
    install $screen > /dev/null
    Xvfb :9 -nolisten local -screen 0 1000x760x24 > /dev/null 2>&1 &
    export DISPLAY=:9
    for second in $(seq 30); do
        xwininfo -root > /dev/null 2>&1 && break
        sleep 1
    done
    xwininfo -root > /dev/null 2>&1 || { echo "the test's own screen did not start"; exit 1; }
    "$1/viib-app" &
    app=$!
    colours=0
    # An empty window has one colour.
    for second in $(seq 60); do
        kill -0 $app || { echo "the app ended by itself"; exit 1; }
        if xwininfo -root -tree 2> /dev/null | grep -q '"viib"'; then
            colours=$(import -silent -window root png:- | identify -format %k -)
            [ "$colours" -gt 30 ] && break
        fi
        sleep 2
    done
    import -silent -window root "/results/$kind.png"
    echo "colours on the screen: $colours"
    [ "$colours" -gt 30 ]
    kill $app
}

echo "== the system is ready"
refresh
case "$kind" in
    package)
        echo "== it installs"
        install "$file"
        [ -s /usr/share/applications/viib.desktop ]
        starts /usr/bin
        echo "== it can be removed"
        remove
        for left in /usr/bin/viib /usr/bin/viib-app /usr/share/applications/viib.desktop; do
            if [ -e "$left" ]; then echo "$left is still there"; exit 1; fi
        done
        ;;
    archive)
        # shellcheck disable=SC2086
        install $needs > /dev/null
        echo "== it unpacks"
        mkdir /opt/viib
        tar -C /opt/viib -xzf "$file"
        starts /opt/viib
        echo "== it can be removed"
        rm -r /opt/viib
        ;;
    script)
        # shellcheck disable=SC2086
        install $fetching > /dev/null
        echo "== it fetches the viib command"
        mkdir /opt/viib
        cd /opt/viib
        sh "$file"
        echo "== the viib command runs"
        ./viib --version
        ;;
esac
echo "== done"
