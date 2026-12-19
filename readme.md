tuningfork
==========

## NAME

tuningfork - reference signal generator for the electric field spectrum of the FNIRSI GC-03

## DESCRIPTION

A field strength measurement reduces a succession of samples to a single number. A waveform preserves their variation in time, and a spectrum reveals the frequencies of which that variation is composed. Once these quantities become available on an instrument, its timebase and frequency scale become quantities that can themselves be examined.

The difficulty of doing so with environmental fields is that the signal being measured is generally unknown. Even the mains, though a useful source of a nominal 50 Hz signal and its harmonics, provides little freedom in choosing the frequencies at which to examine the instrument. A signal generated independently of the instrument permits an experiment in which the frequency is known before the measurement is made.

*tuningfork* is a small instrument, built around an ESP8266, for this purpose. It was developed for the FNIRSI GC-03 running my custom unreleased fork of [Rad Pro](https://github.com/Gissio/radpro) with an EMF scope. A wire connected to the ESP8266 produces an alternating electric field which the GC-03 picks up in much the same way as other fields in its surroundings. The generator and the instrument have separate clocks, and there is no electrical connection between them.

The generator proceeds through thirteen tones and five sampling rates. At each step its OLED shows the frequencies expected in the spectrum, including those arising from aliasing. Both the applied signal and the expected result are thus available at the point of measurement. The sequence examines the frequency scale, the sampling rate, the behaviour of the spectrum between frequency bins, and the response of the electric field channel at higher frequencies.

![The reference generator beside the GC-03, displaying the expected and observed spectrum of a 77.5 Hz tone.](docs/img0.jpg)

![The reference generator beside the GC-03, displaying the expected and observed spectrum of a 132.5 Hz tone.](docs/img1.jpg)

## PRINCIPLE

A square wave is particularly useful as a reference signal because it contains several frequencies in a known relation to one another. A square wave of frequency `f` and equal high and low periods contains the odd harmonics `3f`, `5f`, `7f`, and so on. Their amplitudes relative to the fundamental are `1/3`, `1/5`, `1/7`, etc., corresponding to approximately -10, -14 and -17 dB. One generator therefore supplies a succession of spectral lines as well as a fundamental frequency.

Sampling gives rise to a further relation. A component above half the sampling frequency appears at a lower frequency in the spectrum. For a component of frequency `F` and sampling rate `fs`, its apparent frequency is given by

```
r = F mod fs
alias = min(r, fs - r)
```

This relation applies to every harmonic independently. At a sampling rate of 1000 Hz, for instance, a square wave of 217.5 Hz gives components at 217.5, 652.5 and 1087.5 Hz. The spectrum consequently contains a fundamental at 217.5 Hz, a third harmonic folded to 347.5 Hz and a fifth folded to 87.5 Hz. The generator calculates these positions for every step from the tone and the selected sampling rate.

The observed positions examine the timebase and frequency scale of the instrument. The relative magnitudes and the presence of the harmonics reveal the response of the electric field pickup and its analogue front end. The frequency test and the study of the analogue response can thus be made with the same source.

## THE SEQUENCE

The first four frequencies lie on the 2.5 Hz bins of the 1 kHz spectrum and are chosen away from 50 Hz and its harmonics. The next two lie above the Nyquist frequency; their fundamentals are seen at the frequencies predicted by folding. The seventh lies halfway between two adjacent bins. With the nominal sampling rate the two neighbouring bars have equal height, making their relative heights a useful indication of small departures from the nominal frequency scale.

The remaining steps extend the experiment to progressively higher sampling rates. All frequencies in the table are in hertz except the sampling rate, which is in kilohertz. `a` denotes a folded component.

```
step   rate      tone       fundamental   third       fifth
  1       1      77.50          77.5       232.5       387.5
  2       1     132.50         132.5       397.5       337.5a
  3       1     217.50         217.5       347.5a       87.5a
  4       1     377.50         377.5       132.5a      112.5a
  5       1     700.00         300.0a      100.0a      500.0a
  6       1     900.00         100.0a      300.0a      500.0a
  7       1      78.75         equal bars at 77.5 and 80.0 Hz
  8      10    1000.00        1000        3000        5000
  9      10    3000.00        3000        1000a       5000a
 10      10    7000.00        3000a       1000a       5000a
 11      20    5000.00        5000        5000a       5000a
 12      50   15000.00       15000        5000a      25000a
 13     100   40000.00       40000       20000a          0a
```

The entries give the nominal positions of the individual components. Where several harmonics fold to the same frequency, their contributions occur in the same part of the spectrum. The resolution with which the positions can be observed is set by the length of the spectral transform: 2.5 Hz at 1 kHz, and the sampling rate divided by 512 at the higher rates.

## HARDWARE

An ESP8266 board with a 26 MHz crystal, 4 MB of flash, a 128 by 64 SSD1306 OLED and a FLASH button. The ideaspark ESP8266 board, version 2.1, contains all of these.

```
GPIO13 (D7)     signal, a wire about 20 cm long
GPIO12, GPIO14  OLED, SDA and SCL in either order
GPIO0           FLASH button
```

The firmware finds the order of the OLED connections and reports it over the serial port. The FRC1 hardware timer counts the 80 MHz APB clock and toggles GPIO13 every half period. The timer divisor is chosen by rounding the required period to the nearest clock count. Wi-Fi is switched off during operation.

Hold the free end of the signal wire 1 to 2 cm from the top of the GC-03. The wire and the instrument are separated by air. For comparisons between frequencies, keep their relative positions constant.

## BUILDING

The firmware is built with Espressif's ESP8266 NONOS SDK and the xtensa-lx106-elf toolchain. The build also uses a host C compiler for *radchk*, *esptool* to write the firmware and *picocom* to read the serial output.

Place the SDK beside the *tuningfork* source directory. The toolchain and SDK can be obtained from Espressif:

```
curl -LO https://dl.espressif.com/dl/xtensa-lx106-elf-gcc8_4_0-esp-2020r3-linux-amd64.tar.gz
tar xzf xtensa-lx106-elf-gcc8_4_0-esp-2020r3-linux-amd64.tar.gz
git clone --depth 1 https://github.com/espressif/ESP8266_NONOS_SDK.git
export PATH=$PWD/xtensa-lx106-elf/bin:$PATH
```

From the *tuningfork* source directory:

```
make
make flash
```

The first command builds *tuningfork-0x00000.bin*, *tuningfork-0x10000.bin* and *radchk*. The second erases and writes the ESP8266 flash, including the SDK's RF initialisation data. Power-cycle the board after flashing.

The default SDK directory is `../ESP8266_NONOS_SDK` and the default serial device is `/dev/ttyUSB0`. They may be specified on the command line:

```
make SDK=/opt/ESP8266_NONOS_SDK
make flash SDK=/opt/ESP8266_NONOS_SDK PORT=/dev/ttyUSB1
make mon PORT=/dev/ttyUSB1
```

The monitor opens the serial port at 115200 baud. Ctrl-a followed by Ctrl-x leaves it. `make clean` removes the generated files.

*radchk* can also be built on its own with `make radchk`.

## OPERATION

Open the electric field spectrum, *E spec*, on the GC-03 and set the sampling rate indicated on the generator. The OLED shows the current step, the sampling rate, the transmitted tone, and the positions and relative levels of its first three odd harmonics. An `A` beside a line marks an alias. For example, the third step displays the following frequencies:

```
STEP 03/13
E spec 1kHz
TONE 217.50Hz
EXPECT       dB
   217.5     0
   347.5   -10 A
    87.5   -14 A
```

The level of each harmonic is given relative to the fundamental of the generated square wave. Compare the indicated frequencies with the peaks on the GC-03 at the resolution of the selected spectrum.

Each step lasts twelve seconds. At the beginning of the sequence, and whenever the sampling rate changes, the generator waits with the tone running until FLASH is pressed. A short press during a step pauses or resumes the sequence; a one-second press advances to the next step. At the end the tone stops, and a short press starts the sequence again.

The serial output records the tone, the expected frequencies of the first five odd harmonics and the button events, with the frequencies printed to a hundredth of a hertz. The seventh step reports the two adjacent bins to be compared.

## RADCHK

The project also provides *radchk*, a host utility for examining signed Rad Pro firmware images for the FNIRSI GC-03 before they are flashed. It reads the image and reports the firmware slot, the initial stack pointer, the reset vector, the locations of the settings and datalog, the stored and computed CRC, and the unused space at the end of the image.

The checks establish that the stack pointer lies in RAM, the entry point is a Thumb address within the firmware slot, the settings page follows the slot, and the stored CRC agrees with the image contents. The reported addresses also permit the flash layouts of two images to be compared directly. This is useful when choosing between the 56 and 64 KiB firmware slots, which place the settings and datalog at different addresses.

```
./radchk radpro-fnirsi-gc03-bg-3.2.bin radpro-fnirsi-gc03-en-3.3.bin
```

Any number of images may be given on the command line. The exit status is 0 when all checks pass, 1 when an image fails a check or cannot be read, and 2 for incorrect usage.

## FILES

```
main.c          signal generator, experiment sequence and OLED display
font.h          8x8 font from Lat15-VGA8 of the Linux console fonts
user_config.h   ESP8266 SDK configuration header
radchk.c        Rad Pro image checker
Makefile        build, flash, monitor and clean targets
docs/           photographs of the apparatus
COPYING         GNU General Public License, version 3
```

## LICENSE

Copyright (C) 2026 Ivan Gaydardzhiev. *tuningfork* is distributed under the GNU General Public License, version 3 only. See [COPYING](COPYING).
