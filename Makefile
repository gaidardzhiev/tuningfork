# Copyright (C) 2026 Ivan Gaydardzhiev
# SPDX-License-Identifier: GPL-3.0-only

SDK ?= $(CURDIR)/ESP8266_NONOS_SDK
PORT ?= /dev/ttyUSB0
XCC = xtensa-lx106-elf-gcc
XCFLAGS = -Os -std=gnu99 -Wall -mlongcalls -mtext-section-literals -ffunction-sections -fdata-sections -DICACHE_FLASH -I$(SDK)/include -I.
XLDFLAGS = -nostdlib -Wl,--no-check-sections -Wl,-static -Wl,--gc-sections -u call_user_start1 -L$(SDK)/lib -L$(SDK)/ld -T$(SDK)/ld/eagle.app.v6.ld
XLIBS = -Wl,--start-group -lc -lgcc -lhal -lphy -lpp -lnet80211 -llwip -lwpa -lcrypto -lmain -ldriver -Wl,--end-group
ESPTOOL = esptool --chip esp8266 -p $(PORT)

all: tuningfork-0x00000.bin radchk

tuningfork.elf: main.c font.h user_config.h
	$(XCC) $(XCFLAGS) $(XLDFLAGS) -o $@ main.c $(XLIBS)

tuningfork-0x00000.bin: tuningfork.elf
	esptool --chip esp8266 elf2image --flash_mode dio --flash_size 4MB -o tuningfork- tuningfork.elf

radchk: radchk.c
	$(CC) -O2 -Wall -o $@ radchk.c

flash: tuningfork-0x00000.bin
	$(ESPTOOL) erase_flash
	$(ESPTOOL) write_flash --flash_mode dio --flash_size 4MB 0x00000 tuningfork-0x00000.bin 0x10000 tuningfork-0x10000.bin 0x3fc000 $(SDK)/bin/esp_init_data_default_v08.bin

mon:
	picocom -b 115200 $(PORT)

clean:
	rm -f tuningfork.elf tuningfork-0x*.bin radchk

.PHONY: all flash mon clean
