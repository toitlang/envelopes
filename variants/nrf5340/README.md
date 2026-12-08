# nRF5340 variants

| Variant | Board | Firmware |
| --- | --- | --- |
| `nrf5340-ebyte` | Ebyte E83-2G4M03S-TB | Toit's reference board with persistent Zephyr settings |
| `nrf5340dk` | Nordic nRF5340 DK | Standalone Toit with the DK's VCOM0 console and peripheral routing |

Both envelopes contain the secure application-core VM and system container.
They use 880 KiB for firmware, 16 KiB for Zephyr settings, and 128 KiB for
Toit storage. The standalone DK variant starts at flash address zero and
replaces any existing application-core bootloader. Use a dedicated test DK or
a separate variant with a compatible bootloader layout if you need to keep it.

## Build locally

Use a Toit checkout with Zephyr envelope support and initialized ESP-IDF and
Mbed TLS submodules. Install CMake, Ninja, a host C/C++ toolchain, Git, Python
3.12 or newer with venv support, device-tree-compiler, gperf, libyaml
development files, and xz-utils. The first build sets up the SDK checkout's
pinned Zephyr workspace and installs the matching Arm SDK under
`build/zephyr-sdk`. To reuse a prepared environment, set `ZEPHYR_BASE`,
`ZEPHYR_PYTHON`, and `ZEPHYR_SDK_INSTALL_DIR`.

```sh
make list-nrf5340
make build-nrf5340 TOIT_DIRECTORY=/path/to/toit
make build-nrf5340 TOIT_DIRECTORY=/path/to/toit NRF5340_VARIANTS=nrf5340dk
```

By default, the builder compiles one matching host SDK and builds every
variant. Set `TOIT_HOST` to an existing matching `toit` executable to reuse
that SDK. Each build writes `build/<variant>/firmware.envelope` after verifying
that the SDK can extract it. The release workflow names the compressed
artifact `firmware-<variant>.envelope.gz`.

## Configure a variant

Copy a variant directory and give it a name starting with `nrf5340`. Set
`board` to the Zephyr secure application-core target.

- Use `prj.conf` for firmware options. This is the Kconfig fragment applied on
  top of the Toit SDK defaults, similar to an ESP32 `sdkconfig` variant.
  For example, set `CONFIG_TOIT_REBOOT_ON_FATAL_ERROR=n` for a debugger build.
- Use `app.overlay` for hardware changes such as console routing, reserved
  GPIOs, controller selection, or flash partitions. For boards using the
  standalone layout, include `../direct-flash.dtsi` and refer to
  `&toit_storage_partition` from the board's `toit,platform` node.

To explore Kconfig options after a build, run
`cmake --build build/<variant> --target menuconfig`. Copy the settings you
want to keep into the variant's `prj.conf`. The resolved settings and device
tree are in `build/<variant>/zephyr/.config` and
`build/<variant>/zephyr/zephyr.dts`.

See [Zephyr Kconfig](https://docs.zephyrproject.org/latest/build/kconfig/setting.html)
and [devicetree overlays](https://docs.zephyrproject.org/latest/build/dts/howtos.html#set-devicetree-overlays)
for the configuration syntax.
