#!/usr/bin/env bash
# =====================================================================
#  NovaOS - distribuição Linux leve com visual estilo macOS
#  Base: Debian 12 + XFCE + Plank + Picom + WhiteSur + "Ajustes Nova"
#
#  Como usar (num Debian/Ubuntu com internet e ~25 GB livres):
#     sudo bash construir-novaos.sh
#  Resultado: ./NovaOS.iso  (grave com balenaEtcher ou Rufus)
#  Teste ANTES numa máquina virtual (VirtualBox / GNOME Boxes).
# =====================================================================
set -euo pipefail

[ "$EUID" -eq 0 ] || { echo "Rode com sudo: sudo bash $0"; exit 1; }

NOME="NovaOS"
RAIZ="$(pwd)"
WORK="$RAIZ/build-$NOME"

echo ">> Instalando ferramentas de build..."
apt-get update
apt-get install -y live-build debootstrap debian-archive-keyring git xorriso squashfs-tools

rm -rf "$WORK"; mkdir -p "$WORK"; cd "$WORK"

echo ">> Configurando live-build..."
lb config \
  --distribution bookworm \
  --architectures amd64 \
  --binary-images iso-hybrid \
  --debian-installer none \
  --archive-areas "main contrib non-free non-free-firmware" \
  --apt-recommends false \
  --apt-indices false \
  --memtest none \
  --linux-flavours amd64 \
  --chroot-squashfs-compression-type xz \
  --iso-volume "$NOME" \
  --iso-application "$NOME" \
  --bootappend-live "boot=live components quiet splash persistence locales=pt_BR.UTF-8 keyboard-layouts=br timezone=America/Sao_Paulo"

# ---------------------------------------------------------------------
# 1) PACOTES
# ---------------------------------------------------------------------
mkdir -p config/package-lists
cat > config/package-lists/nova.list.chroot <<'PKG_EOF'
# --- Base gráfica ---
xserver-xorg
xserver-xorg-input-libinput
libgl1-mesa-dri
xinput
x11-xserver-utils
dconf-cli
lightdm
lightdm-gtk-greeter
xfce4-session
xfce4-panel
xfce4-settings
xfce4-power-manager
xfce4-notifyd
xfce4-screenshooter
xfce4-terminal
xfce4-whiskermenu-plugin
xfce4-pulseaudio-plugin
xfwm4
xfdesktop4
thunar
thunar-archive-plugin
thunar-volman
file-roller
gvfs-backends
mousepad
ristretto
evince
# --- Visual estilo macOS ---
plank
picom
fonts-inter
fonts-noto-color-emoji
python3-gi
gir1.2-gtk-3.0
# --- Rede, som, bluetooth ---
network-manager
network-manager-gnome
pipewire-audio
pulseaudio-utils
pavucontrol
blueman
sudo
# --- Apps (equivalentes aos principais programas) ---
firefox-esr
firefox-esr-l10n-pt-br
libreoffice-writer
libreoffice-calc
libreoffice-impress
libreoffice-gtk3
libreoffice-l10n-pt-br
vlc
gimp
flatpak
wine
wine64
# --- Instalador em HD/SSD vazio (BIOS antiga, UEFI e Secure Boot) ---
calamares
calamares-settings-debian
grub-pc-bin
grub-efi-amd64-bin
grub-efi-amd64-signed
shim-signed
efibootmgr
os-prober
cryptsetup
gparted
# --- Drivers / firmware (inclui MacBooks Intel) ---
firmware-linux
firmware-misc-nonfree
firmware-iwlwifi
firmware-realtek
firmware-atheros
firmware-brcm80211
linux-headers-amd64
broadcom-sta-dkms
# --- Bluetooth completo (fones, teclados, mouses, controles) ---
bluez
bluez-firmware
libspa-0.2-bluetooth
rfkill
# --- Áudio (alto-falantes, fones P2, HDMI, USB, notebooks modernos) ---
wireplumber
pipewire-alsa
alsa-utils
alsa-ucm-conf
firmware-sof-signed
firmware-intel-sound
# --- Vídeo / HDMI / múltiplos monitores / aceleração ---
firmware-amd-graphics
mesa-vulkan-drivers
mesa-va-drivers
mesa-utils
vainfo
intel-media-va-driver-non-free
i965-va-driver
autorandr
arandr
# --- USB, cartões SD, HDs externos, celulares ---
usbutils
usb-modeswitch
usb-modeswitch-data
udisks2
udiskie
exfatprogs
ntfs-3g
dosfstools
hfsprogs
libmtp-runtime
ifuse
usbmuxd
libimobiledevice-utils
pcscd
libccid
# --- Controles de videogame (Xbox, PlayStation, Nintendo, 8BitDo...) ---
joystick
jstest-gtk
evtest
libsdl2-2.0-0
# --- Localização ---
locales
console-setup
PKG_EOF

# ---------------------------------------------------------------------
# 2) HOOK: baixa tema WhiteSur, ícones, cursores e gera wallpapers
# ---------------------------------------------------------------------
mkdir -p config/hooks/live
cat > config/hooks/live/0100-visual.hook.chroot <<'HOOK_EOF'
#!/bin/bash
set -e
export DEBIAN_FRONTEND=noninteractive

apt-get install -y --no-install-recommends git sassc libglib2.0-dev-bin \
    gtk2-engines-murrine ca-certificates imagemagick

cd /tmp
git clone --depth 1 https://github.com/vinceliuice/WhiteSur-gtk-theme.git
git clone --depth 1 https://github.com/vinceliuice/WhiteSur-icon-theme.git
git clone --depth 1 https://github.com/vinceliuice/WhiteSur-cursors.git

( cd WhiteSur-gtk-theme  && ./install.sh -d /usr/share/themes -t all -c light -c dark )
( cd WhiteSur-icon-theme && ./install.sh -d /usr/share/icons )
( cd WhiteSur-cursors    && ./install.sh )

# Wallpapers gerados (sem depender de arquivos externos)
mkdir -p /usr/share/backgrounds/nova
cd /usr/share/backgrounds/nova
convert -size 2560x1600 radial-gradient:'#8b6cff-#0a1030'  aurora.jpg
convert -size 2560x1600 radial-gradient:'#ff8a5c-#2a0f3a'  entardecer.jpg
convert -size 2560x1600 radial-gradient:'#3ddbd9-#06202b'  oceano.jpg
convert -size 2560x1600 radial-gradient:'#9aa5b1-#14171c'  grafite.jpg

# Limpeza
rm -rf /tmp/WhiteSur-*
apt-get purge -y sassc imagemagick || true
apt-get autoremove -y || true
apt-get clean

chmod +x /usr/local/bin/nova-ajustes

# Serviços de hardware ativos desde o primeiro boot
systemctl enable bluetooth || true
systemctl enable pcscd.socket || true

# ---- Redução de tamanho (para caber folgado em pendrive de 8 GB) ----
# Remove os headers do kernel só se o driver Wi-Fi Broadcom já foi compilado
if find /lib/modules -name 'wl.ko*' | grep -q .; then
  apt-get purge -y 'linux-headers-*' || true
fi
apt-get autoremove -y --purge || true
rm -rf /usr/share/doc/* /usr/share/man/* /usr/share/info/* \
       /usr/share/lintian/* /usr/share/groff/*
# Mantém apenas idiomas português e inglês
find /usr/share/locale -mindepth 1 -maxdepth 1 \
     ! -name 'pt*' ! -name 'en*' ! -name 'locale.alias' -exec rm -rf {} +
rm -rf /var/cache/apt/* /var/lib/apt/lists/* /tmp/* /var/log/*.log
HOOK_EOF
chmod +x config/hooks/live/0100-visual.hook.chroot

# ---------------------------------------------------------------------
# 3) ARQUIVOS DO SISTEMA
# ---------------------------------------------------------------------
INC=config/includes.chroot
mkdir -p $INC/usr/local/bin $INC/usr/share/applications $INC/etc/lightdm \
         $INC/etc/skel/.config/autostart \
         $INC/etc/skel/.config/plank/dock1/launchers \
         $INC/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml

# --- Tela de login ---
cat > $INC/etc/lightdm/lightdm-gtk-greeter.conf <<'EOF'
[greeter]
theme-name=WhiteSur-Dark
icon-theme-name=WhiteSur-dark
font-name=Inter 11
background=/usr/share/backgrounds/nova/aurora.jpg
clock-format=%a %d %b  %H:%M
indicators=~host;~spacer;~clock;~spacer;~session;~power
EOF

# --- Painel superior (barra de menu estilo macOS) ---
cat > $INC/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml <<'XML_EOF'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfce4-panel" version="1.0">
  <property name="configver" type="int" value="2"/>
  <property name="panels" type="array">
    <value type="int" value="1"/>
    <property name="panel-1" type="empty">
      <property name="position" type="string" value="p=6;x=0;y=0"/>
      <property name="length" type="uint" value="100"/>
      <property name="position-locked" type="bool" value="true"/>
      <property name="size" type="uint" value="28"/>
      <property name="plugin-ids" type="array">
        <value type="int" value="1"/>
        <value type="int" value="2"/>
        <value type="int" value="3"/>
        <value type="int" value="4"/>
        <value type="int" value="5"/>
      </property>
    </property>
  </property>
  <property name="plugins" type="empty">
    <property name="plugin-1" type="string" value="whiskermenu"/>
    <property name="plugin-2" type="string" value="separator">
      <property name="expand" type="bool" value="true"/>
      <property name="style" type="uint" value="0"/>
    </property>
    <property name="plugin-3" type="string" value="systray"/>
    <property name="plugin-4" type="string" value="pulseaudio"/>
    <property name="plugin-5" type="string" value="clock">
      <property name="digital-format" type="string" value="%a %d %b  %H:%M"/>
    </property>
  </property>
</channel>
XML_EOF

# --- Autostart: dock, efeitos e reaplicação das preferências ---
cat > $INC/etc/skel/.config/autostart/plank.desktop <<'EOF'
[Desktop Entry]
Type=Application
Name=Dock
Exec=plank
EOF
cat > $INC/etc/skel/.config/autostart/nova-aplicar.desktop <<'EOF'
[Desktop Entry]
Type=Application
Name=Aplicar preferências Nova
Exec=sh -c "sleep 3 && nova-ajustes --aplicar"
EOF

# --- Itens iniciais da dock ---
mk() { printf '[PlankDockItemPreferences]\nLauncher=file:///usr/share/applications/%s\n' "$2" \
        > "$INC/etc/skel/.config/plank/dock1/launchers/$1.dockitem"; }
mk 01-firefox   firefox-esr.desktop
mk 02-arquivos  thunar.desktop
mk 03-writer    libreoffice-writer.desktop
mk 04-vlc       vlc.desktop
mk 05-gimp      gimp.desktop
mk 06-terminal  xfce4-terminal.desktop
mk 07-ajustes   nova-ajustes.desktop

# --- Hotplug: controles, Bluetooth e USB funcionando ao conectar ---
mkdir -p $INC/etc/udev/rules.d $INC/etc/modules-load.d $INC/etc/bluetooth

cat > $INC/etc/udev/rules.d/70-nova-controles.rules <<'EOF'
# Libera controles para o usuário logado (sem precisar de root)
SUBSYSTEM=="input", ENV{ID_INPUT_JOYSTICK}=="1", TAG+="uaccess"
KERNEL=="uinput", SUBSYSTEM=="misc", TAG+="uaccess", OPTIONS+="static_node=uinput"
# USB: Sony, Microsoft, Nintendo, 8BitDo, Logitech, PDP, Razer, Valve, Hori, PowerA
KERNEL=="hidraw*", ATTRS{idVendor}=="054c", TAG+="uaccess"
KERNEL=="hidraw*", ATTRS{idVendor}=="045e", TAG+="uaccess"
KERNEL=="hidraw*", ATTRS{idVendor}=="057e", TAG+="uaccess"
KERNEL=="hidraw*", ATTRS{idVendor}=="2dc8", TAG+="uaccess"
KERNEL=="hidraw*", ATTRS{idVendor}=="046d", TAG+="uaccess"
KERNEL=="hidraw*", ATTRS{idVendor}=="0e6f", TAG+="uaccess"
KERNEL=="hidraw*", ATTRS{idVendor}=="1532", TAG+="uaccess"
KERNEL=="hidraw*", ATTRS{idVendor}=="28de", TAG+="uaccess"
KERNEL=="hidraw*", ATTRS{idVendor}=="0f0d", TAG+="uaccess"
KERNEL=="hidraw*", ATTRS{idVendor}=="20d6", TAG+="uaccess"
# Bluetooth: PlayStation, Xbox, Nintendo
SUBSYSTEM=="hidraw", KERNELS=="*:054C:*", TAG+="uaccess"
SUBSYSTEM=="hidraw", KERNELS=="*:045E:*", TAG+="uaccess"
SUBSYSTEM=="hidraw", KERNELS=="*:057E:*", TAG+="uaccess"
EOF

cat > $INC/etc/modules-load.d/nova-controles.conf <<'EOF'
joydev
uinput
xpad
hid_playstation
hid_sony
hid_nintendo
hidp
EOF

cat > $INC/etc/bluetooth/main.conf <<'EOF'
[General]
ControllerMode = dual
FastConnectable = true
JustWorksRepairing = always
[Policy]
AutoEnable = true
EOF

cat > $INC/etc/bluetooth/input.conf <<'EOF'
[General]
UserspaceHID = true
ClassicBondedOnly = false
EOF

# Pendrives, cartões SD e HDs externos montam sozinhos
cat > $INC/etc/skel/.config/autostart/udiskie.desktop <<'EOF'
[Desktop Entry]
Type=Application
Name=Automontagem USB
Exec=udiskie -a -n -t
EOF

# --- Atalho do app de ajustes ---
cat > $INC/usr/share/applications/nova-ajustes.desktop <<'EOF'
[Desktop Entry]
Type=Application
Name=Ajustes Nova
Comment=Personalize aparência, dock, janelas e mais
Exec=nova-ajustes
Icon=preferences-desktop
Categories=Settings;
EOF

# --- Atalho "Instalar NovaOS" (menu, dock e área de trabalho) ---
cat > $INC/usr/share/applications/nova-instalar.desktop <<'EOF'
[Desktop Entry]
Type=Application
Name=Instalar NovaOS
Comment=Instala o NovaOS no HD ou SSD deste computador
Exec=sudo -E calamares
Icon=system-software-install
Terminal=false
Categories=System;
EOF
mkdir -p $INC/etc/skel/Desktop
cp $INC/usr/share/applications/nova-instalar.desktop $INC/etc/skel/Desktop/
chmod +x $INC/etc/skel/Desktop/nova-instalar.desktop
mk 00-instalar nova-instalar.desktop

# ---------------------------------------------------------------------
# 4) APP "AJUSTES NOVA" (central de personalização)
# ---------------------------------------------------------------------
cat > $INC/usr/local/bin/nova-ajustes <<'PY_EOF'
#!/usr/bin/env python3
"""Ajustes Nova - central de personalização do NovaOS."""
import glob, json, os, subprocess, sys
import gi
gi.require_version("Gtk", "3.0")
from gi.repository import Gtk, GLib

CFG = os.path.expanduser("~/.config/nova/config.json")
PADRAO = {
    "modo": "Dark", "cor": "default",
    "fonte": "Inter", "fonte_tam": 10, "cursor": "WhiteSur-cursors",
    "wallpaper": "/usr/share/backgrounds/nova/aurora.jpg",
    "dock_icone": 48, "dock_zoom": True, "dock_zoom_pct": 150,
    "dock_pos": "bottom", "dock_hide": "intelligent",
    "botoes": "esquerda", "raio": 12, "blur": 5, "opac_inativa": 0.95,
    "sombras": True, "efeitos": True,
    "painel_alt": 28, "painel_opac": 0.5, "relogio": "%a %d %b  %H:%M",
    "scroll_natural": True, "tap_clicar": True,
}

# ------------------------- persistência -------------------------
def carregar():
    c = dict(PADRAO)
    try:
        with open(CFG) as f:
            c.update(json.load(f))
    except Exception:
        pass
    return c

def salvar(c):
    os.makedirs(os.path.dirname(CFG), exist_ok=True)
    with open(CFG, "w") as f:
        json.dump(c, f, indent=2)

# ------------------------- helpers de sistema -------------------------
def run(*a):
    try:
        subprocess.run(a, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except FileNotFoundError:
        pass

def xf(canal, prop, val, tipo=None):
    if tipo is None:
        if isinstance(val, bool): tipo = "bool"
        elif isinstance(val, int): tipo = "int"
        elif isinstance(val, float): tipo = "double"
        else: tipo = "string"
    if isinstance(val, bool):
        val = "true" if val else "false"
    run("xfconf-query", "-c", canal, "-p", prop, "-n", "-t", tipo, "-s", str(val))

def dock(chave, val):
    run("dconf", "write", "/net/launchpad/plank/docks/dock1/" + chave, val)

def picom(c):
    run("pkill", "-x", "picom")
    if not c["efeitos"]:
        return
    blur = ('blur-method = "dual_kawase";\nblur-strength = %d;' % c["blur"]
            if c["blur"] > 0 else 'blur-method = "none";')
    txt = f'''backend = "glx";
vsync = true;
corner-radius = {c["raio"]};
rounded-corners-exclude = ["window_type = 'dock'", "window_type = 'desktop'"];
{blur}
shadow = {str(c["sombras"]).lower()};
shadow-radius = 18;
shadow-opacity = 0.35;
shadow-offset-x = -14;
shadow-offset-y = -10;
shadow-exclude = ["window_type = 'dock'", "window_type = 'desktop'", "class_g = 'Plank'"];
inactive-opacity = {c["opac_inativa"]};
frame-opacity = 1.0;
fading = true;
fade-in-step = 0.06;
fade-out-step = 0.06;
'''
    p = os.path.expanduser("~/.config/picom/picom.conf")
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w") as f:
        f.write(txt)
    try:
        subprocess.Popen(["picom", "-b", "--config", p],
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except FileNotFoundError:
        pass

def touchpad(c):
    try:
        nomes = subprocess.run(["xinput", "list", "--name-only"],
                               capture_output=True, text=True).stdout.splitlines()
    except FileNotFoundError:
        return
    for n in nomes:
        if "touchpad" in n.lower() or "trackpad" in n.lower():
            run("xinput", "set-prop", n, "libinput Natural Scrolling Enabled",
                str(int(c["scroll_natural"])))
            run("xinput", "set-prop", n, "libinput Tapping Enabled",
                str(int(c["tap_clicar"])))

# ------------------------- aplicar tudo -------------------------
def aplicar(c):
    escuro = c["modo"] == "Dark"
    tema = "WhiteSur-" + c["modo"] + ("" if c["cor"] == "default" else "-" + c["cor"])

    # Aparência
    xf("xsettings", "/Net/ThemeName", tema)
    xf("xsettings", "/Net/IconThemeName", "WhiteSur-dark" if escuro else "WhiteSur-light")
    xf("xsettings", "/Gtk/CursorThemeName", c["cursor"])
    xf("xsettings", "/Gtk/FontName", "%s %d" % (c["fonte"], c["fonte_tam"]))

    # Janelas (botões à esquerda = estilo macOS)
    xf("xfwm4", "/general/theme", tema)
    xf("xfwm4", "/general/button_layout", "CHM|" if c["botoes"] == "esquerda" else "|HMC")
    xf("xfwm4", "/general/title_alignment", "center")
    xf("xfwm4", "/general/use_compositing", False)  # o picom cuida dos efeitos

    # Papel de parede
    props = subprocess.run(["xfconf-query", "-c", "xfce4-desktop", "-l"],
                           capture_output=True, text=True).stdout.split()
    alvo = [p for p in props if p.endswith("/last-image")] or \
           ["/backdrop/screen0/monitor0/workspace0/last-image"]
    for p in alvo:
        xf("xfce4-desktop", p, c["wallpaper"])

    # Dock
    dock("icon-size", str(c["dock_icone"]))
    dock("zoom-enabled", str(c["dock_zoom"]).lower())
    dock("zoom-percent", str(c["dock_zoom_pct"]))
    dock("position", "'%s'" % c["dock_pos"])
    dock("hide-mode", "'%s'" % c["dock_hide"])
    dock("theme", "'Transparent'")

    # Painel superior
    xf("xfce4-panel", "/panels/panel-1/size", c["painel_alt"], "uint")
    xf("xfce4-panel", "/panels/panel-1/background-style", 1, "uint")
    run("xfconf-query", "-c", "xfce4-panel", "-p", "/panels/panel-1/background-rgba",
        "-n", "-a", "-t", "double", "-s", "0", "-t", "double", "-s", "0",
        "-t", "double", "-s", "0", "-t", "double", "-s", str(c["painel_opac"]))
    xf("xfce4-panel", "/plugins/plugin-5/digital-format", c["relogio"])

    # Efeitos e entrada
    picom(c)
    touchpad(c)

# ------------------------- interface -------------------------
class Ajustes(Gtk.Window):
    def __init__(self):
        super().__init__(title="Ajustes Nova")
        self.set_default_size(680, 560)
        self.c = carregar()
        self._timer = None
        nb = Gtk.Notebook()
        self.add(nb)
        for nome, fn in [("Aparência", self.p_aparencia), ("Desktop", self.p_desktop),
                         ("Dock", self.p_dock), ("Janelas", self.p_janelas),
                         ("Painel", self.p_painel), ("Entrada", self.p_entrada),
                         ("Perfis", self.p_perfis)]:
            nb.append_page(fn(), Gtk.Label(label=nome))

    # --- widgets reutilizáveis ---
    def grade(self):
        return Gtk.Grid(row_spacing=16, column_spacing=20, margin=24)

    def lin(self, g, txt, w):
        r = len(g.get_children()) // 2
        w.set_hexpand(True)
        g.attach(Gtk.Label(label=txt, xalign=0), 0, r, 1, 1)
        g.attach(w, 1, r, 1, 1)

    def set(self, k, v):
        self.c[k] = v
        salvar(self.c)
        if self._timer:
            GLib.source_remove(self._timer)
        self._timer = GLib.timeout_add(350, self._aplicar)

    def _aplicar(self):
        self._timer = None
        aplicar(self.c)
        return False

    def combo(self, k, ops):
        w = Gtk.ComboBoxText()
        for rotulo, val in ops:
            w.append(str(val), rotulo)
        w.set_active_id(str(self.c[k]))
        w.connect("changed", lambda x: self.set(k, x.get_active_id()))
        return w

    def esc(self, k, a, b, passo):
        w = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, a, b, passo)
        inteiro = passo >= 1
        w.set_digits(0 if inteiro else 2)
        w.set_value(self.c[k])
        w.connect("value-changed", lambda x: self.set(
            k, int(x.get_value()) if inteiro else round(x.get_value(), 2)))
        return w

    def chave(self, k):
        w = Gtk.Switch(active=self.c[k], halign=Gtk.Align.START)
        w.connect("notify::active", lambda x, _: self.set(k, x.get_active()))
        return w

    # --- abas ---
    def p_aparencia(self):
        g = self.grade()
        self.lin(g, "Modo", self.combo("modo", [("Escuro", "Dark"), ("Claro", "Light")]))
        cores = [("Azul (padrão)", "default"), ("Roxo", "purple"), ("Rosa", "pink"),
                 ("Vermelho", "red"), ("Laranja", "orange"), ("Amarelo", "yellow"),
                 ("Verde", "green"), ("Cinza", "grey")]
        self.lin(g, "Cor de destaque", self.combo("cor", cores))
        e = Gtk.Entry(text=self.c["fonte"])
        e.connect("changed", lambda x: self.set("fonte", x.get_text()))
        self.lin(g, "Fonte do sistema", e)
        self.lin(g, "Tamanho da fonte", self.esc("fonte_tam", 8, 16, 1))
        return g

    def p_desktop(self):
        g = self.grade()
        pre = sorted(glob.glob("/usr/share/backgrounds/nova/*.jpg"))
        self.lin(g, "Papéis de parede",
                 self.combo_arquivos(pre))
        fc = Gtk.FileChooserButton(title="Escolher imagem",
                                   action=Gtk.FileChooserAction.OPEN)
        filt = Gtk.FileFilter()
        filt.set_name("Imagens")
        filt.add_mime_type("image/*")
        fc.add_filter(filt)
        fc.connect("file-set", lambda x: self.set("wallpaper", x.get_filename()))
        self.lin(g, "Usar sua imagem", fc)
        return g

    def combo_arquivos(self, caminhos):
        w = Gtk.ComboBoxText()
        for p in caminhos:
            w.append(p, os.path.splitext(os.path.basename(p))[0].capitalize())
        w.set_active_id(self.c["wallpaper"])
        w.connect("changed", lambda x: x.get_active_id() and self.set("wallpaper", x.get_active_id()))
        return w

    def p_dock(self):
        g = self.grade()
        self.lin(g, "Tamanho dos ícones", self.esc("dock_icone", 24, 96, 1))
        self.lin(g, "Ampliação ao passar o mouse", self.chave("dock_zoom"))
        self.lin(g, "Intensidade da ampliação (%)", self.esc("dock_zoom_pct", 100, 250, 5))
        self.lin(g, "Posição", self.combo("dock_pos", [
            ("Embaixo", "bottom"), ("Esquerda", "left"), ("Direita", "right"), ("Topo", "top")]))
        self.lin(g, "Esconder", self.combo("dock_hide", [
            ("Inteligente", "intelligent"), ("Nunca", "none"),
            ("Automático", "auto"), ("Ao maximizar janela", "window-dodge")]))
        return g

    def p_janelas(self):
        g = self.grade()
        self.lin(g, "Efeitos visuais (desligue em PCs antigos)", self.chave("efeitos"))
        self.lin(g, "Botões das janelas", self.combo("botoes", [
            ("Esquerda (estilo Mac)", "esquerda"), ("Direita", "direita")]))
        self.lin(g, "Cantos arredondados", self.esc("raio", 0, 24, 1))
        self.lin(g, "Desfoque de fundo (blur)", self.esc("blur", 0, 12, 1))
        self.lin(g, "Opacidade de janelas inativas", self.esc("opac_inativa", 0.6, 1.0, 0.05))
        self.lin(g, "Sombras", self.chave("sombras"))
        return g

    def p_painel(self):
        g = self.grade()
        self.lin(g, "Altura da barra superior", self.esc("painel_alt", 22, 48, 1))
        self.lin(g, "Opacidade da barra", self.esc("painel_opac", 0.0, 1.0, 0.05))
        e = Gtk.Entry(text=self.c["relogio"])
        e.connect("changed", lambda x: self.set("relogio", x.get_text()))
        self.lin(g, "Formato do relógio", e)
        return g

    def p_entrada(self):
        g = self.grade()
        self.lin(g, "Rolagem natural (touchpad)", self.chave("scroll_natural"))
        self.lin(g, "Toque para clicar", self.chave("tap_clicar"))
        return g

    def p_perfis(self):
        g = self.grade()
        for rotulo, fn in [("Exportar meu tema...", lambda *_: self.arquivo(True)),
                           ("Importar tema...", lambda *_: self.arquivo(False)),
                           ("Restaurar padrão", self.restaurar)]:
            b = Gtk.Button(label=rotulo)
            b.connect("clicked", fn)
            g.attach(b, 0, len(g.get_children()), 1, 1)
        return g

    def arquivo(self, exportar):
        acao = Gtk.FileChooserAction.SAVE if exportar else Gtk.FileChooserAction.OPEN
        d = Gtk.FileChooserDialog(title="Tema Nova", parent=self, action=acao)
        d.add_buttons("Cancelar", Gtk.ResponseType.CANCEL, "OK", Gtk.ResponseType.OK)
        if exportar:
            d.set_current_name("meu-tema-nova.json")
        if d.run() == Gtk.ResponseType.OK:
            p = d.get_filename()
            if exportar:
                salvar(self.c)
                with open(p, "w") as f:
                    json.dump(self.c, f, indent=2)
            else:
                with open(p) as f:
                    self.c.update(json.load(f))
                salvar(self.c)
                aplicar(self.c)
        d.destroy()

    def restaurar(self, *_):
        self.c = dict(PADRAO)
        salvar(self.c)
        aplicar(self.c)

if __name__ == "__main__":
    if "--aplicar" in sys.argv:
        aplicar(carregar())
    else:
        w = Ajustes()
        w.connect("destroy", Gtk.main_quit)
        w.show_all()
        Gtk.main()
PY_EOF
chmod +x $INC/usr/local/bin/nova-ajustes

# ---------------------------------------------------------------------
# 5) CONSTRUIR
# ---------------------------------------------------------------------
echo ">> Construindo a ISO (pode levar 20-60 min)..."
lb build

mv -f live-image-amd64.hybrid.iso "$RAIZ/$NOME.iso"
TAM=$(du -m "$RAIZ/$NOME.iso" | cut -f1)
echo
echo "=============================================================="
echo " Tamanho da ISO: ${TAM} MB"
if [ "$TAM" -lt 7000 ]; then
  echo " OK: cabe em pendrive de 8 GB (sobra espaço para persistência)."
else
  echo " ATENÇÃO: grande demais para 8 GB. Remova pacotes (ex.: wine, gimp)."
fi
echo " Pronto: $RAIZ/$NOME.iso"
echo " Login da sessão live: usuário 'user' / senha 'live'"
echo " Grave num pendrive com balenaEtcher e teste."
echo "=============================================================="
