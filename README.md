# PDP2011Nano

The [**PDP-11**](https://en.wikipedia.org/wiki/PDP-11) is Digital Equipment Corporation's 16-bit minicomputer, launched in 1970. It is one of the most influential minicomputers ever built; early Unix and the C language were developed on it.

PDP2011Nano is a PDP-11 FPGA core for Tang and MiSTle boards, derived from the [pdp2011](https://pdp2011.sytse.net) core. It adds features such as TN20k 32-bit DRAM support, pipelined MMU, modified disk controllers, tape controller and sdcard interface apart from a hardwired [VT52](https://en.wikipedia.org/wiki/VT52) terminal console, which saves resources so the core fits on a Nano 20k FPGA board.

| Board      | FPGA       |Note|
| ---        |        -   |-|
| [Tang Nano 20k](https://wiki.sipeed.com/nano20k)     | [GW2AR](https://www.gowinsemi.com/en/product/detail/38/)  ||
| [Tang Primer 25K](https://wiki.sipeed.com/hardware/en/tang/tang-primer-25k/primer-25k.html) | [GW5A-25](https://www.gowinsemi.com/en/product/detail/60/) | |
| [MiSTle-25k](https://github.com/MiSTle-Dev/Boards/tree/main/mistle_gw3a_20) |[GW5A-25](https://www.gowinsemi.com/en/product/detail/60/)||
| [MiSTle-20k](https://wiki.sipeed.com/nano20k)     | [GW2AR](https://www.gowinsemi.com/en/product/detail/38/)  ||
| [Tang Mega 138k Pro](https://wiki.sipeed.com/hardware/en/tang/tang-mega-138k/mega-138k-pro.html)|[GW5AST-138](https://www.gowinsemi.com/en/product/detail/60/) |still unstable|
| [Tang Mega NEO 60k Dock / Console 60k](https://wiki.sipeed.com/hardware/en/tang/tang-mega-60k/mega-60k.html) | [GW5AT-60](https://www.gowinsemi.com/en/product/detail/60/) |internal BL616 only|

This project relies on an MPU connected to the FPGA (onboard BL616 or an external one). See the [MiSTle-Dev wiki](https://github.com/MiSTle-Dev/.github/wiki) for details.  

<img src="./.assets/pdp2011nano.png" alt="image" width="80%" height="auto">  

## License

The original pdp2011 VHDL code is copyright © 2008–2025 [Sytse van Slooten](https://pdp2011.sytse.net). See [LICENSE](LICENSE) for the terms.

## Features

* Configurable as PDP-11/20, 11/34, 11/44, 11/45, 11/70 or 11/94
* Disk controllers for RK, RL, RH (RM/RP) disks
* Massbus controller with a TM03 formatter and [TE16/ TU16](https://en.wikipedia.org/wiki/DECtape) drive
* All disks can be mounted at the same time and via dedicated OSD boot priority be selected
* [VT52](https://en.wikipedia.org/wiki/VT52) Terminal interface for an HDMI screen and USB keyboard
* Support for a second terminal via serial interface (TN20k USB-C with M0SDock or PiPico)

## Limitations

* Because of FPGA resource limits there is support for VT52 terminal only. VT100/105 terminal is not available

[!IMPORTANT]
> USB Keyboard with Numpad is needed especially for the VT52 Editor

## Hints for booting disks

All RK, RL, RH and TM03 controllers are present regardless of mounted images.
Mount the image and select its controller under Storage → Boot device, then
reset. The PDP2011 boot ROM attempts the selected device; it does not
automatically choose a mounted image. SD requests for an unmounted image are blocked; a pending request can resume
after an image is mounted, so reset before replacing media.

The size of the .dsk image file is a good clue of what image type you’re looking at:

* 2.5MB is RK05  
* 10MB is RL02 – or 20MB if the image has been sdfmt’ed already  
* 170MB is RP06  

To use RL images (10MB), you must first reformat the image with the sdfmt utility – this will copy the RL image in chunks of 256 bytes, and insert 256 bytes padding after each of those chunks. This is required because the sd controller work only with 512 byte ‘sectors’, but the RL disk has 256 byte sectors – if you forget to do this, the image will not be readable by the controller, and you’ll not be able to boot from it.  

The sdfmt utility works as follows:

```bash
./sdfmt -i ./input image -o ./reformatted output image  
```

copy the output image to your sdcard.  

> [!WARNING]
> Disks tend to get corrupted if PDP isn't shutdown properly by relevant commands like sync, halt, reboot -h

> [!NOTE]  
> As described on Sytse van Slooten [www page](https://pdp2011.sytse.net/wordpress/howto/running/) there are some special settings needed for the various OS  
> **Unix V7** depending on disk image it might require setting PDP type to 45 also might require limit memory to 2MB and also might require limit terminal to 7bit characters in OSD. Load RL image. After promt type 'boot' and after 2nd promt type ‘rl(0,0)rl2unix’.

## combine several RK11 disks into a single drive image

rk0.dsk need to be the operating system disk e.g.RT-11
rk1.dsk, rk2.dsk are the 2nd drive and 3rd drive 

truncate -s 6291456 combined.dsk
dd if=rk0.dsk of=combined.dsk bs=512 conv=notrunc
dd if=rk1.dsk of=combined.dsk bs=512 seek=6144 conv=notrunc
truncate -s 9437184 combined.dsk
dd if=rk2.dsk of=combined.dsk bs=512 seek=12288 conv=notrunc

copy combined.dsk to sdcard
DIR RK1: DIR RK2: etc.
to start a program RUN RK1:PROGRAM.SAV

To create a new file (VT52 Terminal):

```bash
EDIT/K52/CREATE TEST.TXT
```

**PF1 GOULD** + **Command** + **EXIT** + **ENTER** (F1 - Numpad 7 - type exit - Numpad ENTER) this saves the file to disk  
**PF1 GOULD** + **Command** + **QUIT** + **ENTER** (F1 - Numpad 7 - type quit - Numpad ENTER) if you want to cancel writing  

To print on terminal:

```bash
TYPE TEST.TXT
```

## feature candidates

* TN20k support for the [MINC Modular Instrument Computer](https://en.wikipedia.org/wiki/MINC-11?action=edit&redlink=1)
* Networking via an FPGA companion WLAN/LAN modem
