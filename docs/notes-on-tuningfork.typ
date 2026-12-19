#set document(title: "Notes on Tuningfork", author: "Ivan Gaydardzhiev")
#set page(paper: "us-letter", margin: (x: 1.35in, y: 1.2in), numbering: "1")
#set text(font: "New Computer Modern", size: 10.5pt, lang: "en")
#set par(justify: true, leading: 0.62em, first-line-indent: 0pt, spacing: 0.9em)
#set heading(numbering: "1.")
#show heading.where(level: 1): it => {
  v(1.1em, weak: true)
  text(size: 11.5pt, weight: "bold", it)
  v(0.5em, weak: true)
}
#show raw: set text(font: "DejaVu Sans Mono", size: 8.4pt)
#show raw.where(block: true): it => block(
  inset: (left: 1.2em, y: 0.3em),
  width: 100%,
  it,
)

#align(center)[
  #v(0.3em)
  #text(size: 16pt, weight: "bold")[Notes on Tuningfork]
  #v(0.6em)
  #emph[by] \
  Ivan Gaydardzhiev \
]

#v(1.2em)

#align(center)[#text(weight: "bold", size: 10pt)[ABSTRACT]]
#pad(x: 2.2em)[
  #text(size: 9.8pt)[
  Tuningfork is a reference signal generator for the examination of an electric field spectrum on the FNIRSI GC-03. It consists of firmware for the ESP8266 which produces a succession of square waves and calculates the spectral lines corresponding to each wave at a specified sampling rate. The signal is conveyed to the instrument by an electric field, while the expected frequencies are presented independently on a small display and through a serial interface. These notes describe the representation of the experiment, the integer arithmetic of the timer, the harmonic and sampling relations on which the predictions depend, and the control of the generator. A separate program examines the organisation and checksum of Rad Pro firmware images.
  ]
]

#v(0.8em)

= Introduction

A spectrum is obtained from samples taken at particular instants. Its frequency scale depends upon the interval between samples. If the interval differs from the one supposed by the calculation, the frequencies assigned to the components of the signal differ in the same proportion. The examination of this scale requires a source whose period is established independently of the sampling instrument.

Tuningfork was constructed for the FNIRSI GC-03 running Rad Pro with an electric field spectrum display. An ESP8266 drives a square wave onto a wire placed beside the instrument. Each period is derived from the generator's clock, rather than from the instrument's sampling clock. The waveform has the further useful property that one period determines a succession of harmonically related frequencies. A small number of tones can therefore establish a considerable number of points at which the spectrum may be examined.

The generator determines both the signal to be applied and the positions at which its components should appear. One of these operations produces a physical succession of transitions, the other a succession of numbers. The two operations take their parameters from the same representation. Their results are available beside the instrument under examination, and the comparison can be made without transferring a recording to another computer.

= Representation of an experiment

The firmware is contained in `main.c`. Its principal data are in the table `st`. A record of type `St` describes one step:

```c
typedef struct {
    uint32 f;
    uint16 r;
    uint8 sp;
} St;
```

The field `f` is frequency in hundredths of a hertz. The field `r` is the proposed sampling rate of the receiving instrument in kilohertz. The third field selects a particular form of comparison, namely the equality of the two bars adjacent to a frequency lying halfway between their centres. By choosing different units for the two fields, the program represents all thirteen experiments with small integers. In calculations involving both frequencies it multiplies `r` by 100000 to express the sampling rate in the same units as the tone.

The correspondence between the stored quantities and their nominal physical values is

$ f_0 = f / 100, quad F_0 = 1000 r, $

where both $f_0$ and $F_0$ are expressed in hertz. The frequency supplied to the folding calculation is $100 F_0$. Multiplication by an odd integer produces a harmonic directly in the original integer representation.

The table is arranged in groups according to the sampling rate:

```
rate (kHz)   tones (Hz)
     1       77.5, 132.5, 217.5, 377.5,
             700, 900, 78.75
    10       1000, 3000, 7000
    20       5000
    50       15000
   100       40000
```

The tone and the sampling rate play distinct roles. The former determines the timer reload value and hence the electrical signal; the latter determines the numerical prediction. Changing the proposed sampling rate of the receiver does not itself change the wave produced by the generator. Frequencies which are distinct in the physical signal may consequently be made to occupy different or identical positions in the calculated spectrum by changing the sampling rate.

The functions `tone`, `draw` and `report` obtain the necessary quantities from the current record. The same record thus serves as the description of the source, the calculation of the expected result, and the instruction presented to the observer. The form of the experiment is independent of the machinery which presents it.

= Generation of the signal

== The timer and its divisor

The FRC1 timer is operated from the 80 MHz APB clock. At each timer interrupt, `tick` complements a one-bit state and writes the corresponding GPIO set or clear register. GPIO13 is consequently driven alternately high and low. There are two timer intervals in a complete period of the signal.

```c
static void tick(void *a)
{
    lv ^= 1;
    if (lv)
        GPIO_REG_WRITE(GPIO_OUT_W1TS_ADDRESS, 1 << ANT);
    else
        GPIO_REG_WRITE(GPIO_OUT_W1TC_ADDRESS, 1 << ANT);
}
```

The two write registers allow the signal pin to be changed without a read and modification of the other GPIO outputs. The interrupt performs neither the calculation of the expected spectrum nor the writing of a display. Its operation is the same at every frequency.

Let $C$ be the nominal clock frequency, $80 times 10^6$ Hz. For a requested frequency $f_0$, the required number of clock counts in a half period is $C / (2 f_0)$. A reload register holds an integer, so the program uses the nearest integer to this number. In terms of the stored frequency `f`, the expression in `tone` is

```c
RTC_REG_WRITE(FRC1_LOAD_ADDRESS,
    (4000000000u + f / 2) / f);
```

The constant is obtained from $100 C / 2$. If $u = 100 f_0$ is the stored integer frequency, the divisor is

$ D = floor((4 times 10^9 + floor(u/2)) / u). $

This is the nearest integer to $4 times 10^9 / u$, with an exact half rounded upwards. All numerators in the sequence are representable by an unsigned 32-bit integer. The arithmetic requires neither a floating-point operation nor a conversion of the tone into seconds.

At the nominal clock rate the resulting frequency is

$ f_D = C / (2 D). $

Writing the ideal divisor as $D + e$, where $abs(e) <= 1/2$, gives the exact relative error arising from the integer divisor:

$ (f_D - f_0)/f_0 = e/D. $

Its magnitude is at most $1/(2 D)$. This expresses the frequency resolution of the generator in terms of the width of one timer count. At higher frequencies the divisor is smaller and the separation between successive available frequencies becomes greater. Two consecutive divisors give frequencies differing by $C / (2 D (D + 1))$.

The following values result from the integer expression in `tone` with the clock at its nominal rate. The last column is the signed relative error due to the choice of divisor, in parts per million.

```
       f0 (Hz)       D         fD (Hz)      ppm
         77.50    516129       77.500005     0.063
        132.50    301887      132.499909    -0.687
        217.50    183908      217.500054     0.250
        377.50    105960      377.500944     2.500
        700.00     57143      699.998250    -2.500
        900.00     44444      900.009000    10.000
         78.75    507937       78.749924    -0.969
       1000.00     40000     1000.000000     0
       3000.00     13333     3000.075002    25.001
       7000.00      5714     7000.350018    50.003
       5000.00      8000     5000.000000     0
      15000.00      2667    14998.125234  -124.984
      40000.00      1000    40000.000000     0
```

An actual clock frequency $C_a$ sets the timer interval to $D / C_a$. Its frequency contribution is therefore a scale factor $C_a / C$ applied to the values in the table. The calculation of the spectral positions uses the requested frequency $f_0$; the table above gives the correspondence between that representation and the frequency realised by an ideal timer at the nominal clock rate.

== The position of a transition

The timer determines the succession of interrupt instants, while the GPIO register is written by the interrupt routine. If the $j$th write follows its timer instant by a time $l_j$, the transition takes place at

$ t_j = t_0 + j D/C_a + l_j. $

The duration between successive transitions is $D/C_a + l_(j+1) - l_j$. A delay common to all writes changes the phase but leaves the period unchanged; variation of the delay changes the placement of individual edges. The distinction between the timer period and the service of the interrupt is thus part of the description of the waveform.

`start` configures the timer and attaches `tick`. The function `tone` writes the reload value and enables the timer interrupt. The tone persists while the control program waits upon the observer or prepares the next display. `quiet` disables the interrupt and sets both the pin and its state bit to zero. At the end of the sequence the generator consequently returns to a defined electrical state. The wireless interface is placed in `NULL_MODE` at initialisation.

= Harmonics and sampling

== The square wave

Suppose that a periodic voltage takes the value $V$ for half of its period and zero for the other half. Choosing the origin of time at its rising edge, its Fourier representation is

$ v(t) = V/2 + frac(2 V, pi) sum_(j=0)^infinity frac(sin(2 pi (2 j + 1) f_D t), 2 j + 1). $

The constant term is the mean voltage. The alternating terms have odd harmonic orders. This follows by subtracting the mean and observing that the second half of a period is the negative of the first: the integrals determining an even harmonic then cancel. Integration over the two half periods gives the reciprocal relation between the amplitude of an odd harmonic and its harmonic order.

For an odd order $h$, the magnitude relative to the fundamental is $1/h$. On an amplitude scale in decibels this becomes

$ L_h = 20 log_10(1/h) = -20 log_10 h. $

The firmware has a constant table of the rounded values for the first five odd orders:

```c
static const char *const db[] = {"0", "-10", "-14", "-17", "-19"};
```

These are properties of the ideal transmitted waveform, expressed relative to its fundamental. The absolute strength of the electric field at the receiving sensor depends upon the arrangement of the wire and the instrument. For a fixed geometry and a linear, time-invariant electrical response, let $H(F)$ denote the transfer function from the output voltage to the sampled quantity at a physical frequency $F$. For distinct, resolved components before any coincident aliases are combined, the corresponding relative amplitude is

$ R_h = frac(1, h) frac(abs(H(h f_D)), abs(H(f_D))). $

The harmonic content is therefore useful for two purposes. The positions of the components are determined by their frequencies, whereas their relative magnitudes contain information about the response of the coupling and receiving circuit. Moving the wire changes this latter experiment; it does not change the calculation of the harmonic frequencies.

== The folding operation

A signal sampled at rate $F_s$ is represented by values at the instants $n/F_s$, for integer $n$. Consider first a complex exponential of frequency $F$. Its sampled values are

$ x_n = exp(2 pi i F n / F_s). $

Addition of $q F_s$ to $F$, for any integer $q$, leaves every $x_n$ unchanged, since the additional phase is an integral multiple of $2 pi$. Negation of the frequency conjugates the sequence. For real signals the positive and negative frequencies describe the same spectral magnitude. Every frequency thus has a representative in the interval from zero to $F_s/2$.

For nonnegative $F$ let $m$ be its remainder upon division by $F_s$. The representative frequency is

$ A_(F_s)(F) = min(m, F_s - m), quad m = F op("mod") F_s. $

This formula is implemented directly by `fold`:

```c
static uint32 ICACHE_FLASH_ATTR fold(uint32 f,
    uint32 fs, uint8 *a)
{
    uint32 m = f % fs;
    *a = f > fs / 2;
    return m > fs / 2 ? fs - m : m;
}
```

Here both arguments are in hundredths of a hertz. The return value is in the same units. The additional result written through `a` records whether the original frequency exceeded the Nyquist frequency; a component exactly at that frequency may retain its ordinary position.

An equivalent definition, applicable also to negative frequencies, is the distance from $F$ to the nearest integral multiple of $F_s$:

$ A_(F_s)(F) = min_q abs(F - q F_s), $

where $q$ ranges over the integers. This makes the periodicity and reflection of the operation apparent. It also gives a useful bound. By the triangle inequality, changing the physical frequency from $F$ to $G$ can change its distance from the nearest multiple of $F_s$ by at most $abs(F-G)$. Hence

$ abs(A_(F_s)(F) - A_(F_s)(G)) <= abs(F-G). $

For harmonic order $h$ the difference between the nominal and timer-derived positions, at a fixed sampling rate, is therefore bounded by $h abs(f_D-f_0)$. Folding can reverse the direction of a frequency error, but cannot magnify it.

The program calculates the first, third and fifth harmonic on the OLED and the first five odd harmonics in `report`. In either case it calls `fold` on the product of the nominal frequency and the harmonic order. For the third step, the calculations are

$ A_1000(217.5) = 217.5, $
$ A_1000(652.5) = 347.5, $
$ A_1000(1087.5) = 87.5. $

The order of the harmonics in the displayed spectrum consequently need not be the order in which the source contains them. For the 700 Hz tone sampled at 1 kHz even the fundamental appears at a different frequency, namely 300 Hz. These relations follow from the sampling operation itself; the method by which the spectrum is calculated does not enter into the derivation.

== Coincident components

The folding calculation is made for one physical component at a time. If several components have the same representative frequency, their sampled values are superposed. For example, the fifth harmonic of one tone may have the same apparent frequency as the fundamental. At 20 kHz the harmonics of the 5 kHz tone illustrate this particularly simply:

$ A_20000(5000) = A_20000(15000) = A_20000(25000) = 5000. $

Their coefficients in a spectrum combine with their respective phases, rather than forming separate lines or a sum of the decibel values. The same consideration applies at zero and at the Nyquist frequency, where a positive frequency and its negative counterpart are identical in the sampled representation. The table of expected positions describes the images of individual components under the folding operation; the spectrum describes their superposition.

= The frequency scale

== The bins of the spectrum

A transform of $N$ equally spaced samples assigns the frequency $k F_0/N$ to its $k$th bin, when $F_0$ is the sampling rate used to label the scale. The separation of the bins is consequently $F_0/N$. The sequence is adapted to the transform lengths of the receiving spectrum, which are 400 samples at 1 kHz and 512 samples at the higher rates:

```
rate (kHz)     points       bin spacing (Hz)
     1           400              2.5
    10           512             19.53125
    20           512             39.0625
    50           512             97.65625
   100           512            195.3125
```

The first four tones are at bins 31, 53, 87 and 151 of the nominal 1 kHz spectrum. The selection keeps their fundamental frequencies distinct from 50 Hz and its multiples. Since the sample indices are integers, placing a tone at a bin centre is a different experiment from placing it between bin centres. In the former, the peak of an isolated component coincides with a member of the frequency grid.

The timer division and the frequency resolution of the receiver may now be compared numerically. The greatest absolute difference between the nominal and timer-derived fundamentals in the sequence is approximately 1.875 Hz at 15 kHz. At a sampling rate of 50 kHz the bins are approximately 97.66 Hz apart; even the ninth harmonic's displacement arising from this division is bounded by 16.88 Hz. For the nominal clock rates, the corresponding bound for every reported harmonic in the sequence is less than one bin of its proposed spectrum.

The fifth and sixth steps examine the reflection of frequencies lying above the end of the scale. At the higher sampling rates the same operation is examined at other positions, including a coincidence of several folded harmonics. The sequence thus passes from an examination of the scale within one sampling interval to an examination of the equivalences produced by sampling.

== The half-bin step

For the seventh step the tone is 78.75 Hz. With the nominal sampling rate and 400 points its position, expressed in bins, is

$ b = (400 times 78.75)/1000 = 31.5. $

The two nearest centres have frequencies 77.5 and 80 Hz. Their distances from the tone, measured in bins, are equal.

The reason for using this position can be seen by considering a single complex component in a window of $N$ samples. Let $w_n$ be the real window weights and define

$ W(q) = sum_(n=0)^(N-1) w_n exp(-2 pi i q n/N). $

If the tone has position $b$ in units of bins, its contribution to bin $k$ is proportional to $W(k-b)$. Since the weights are real, $W(-q)$ is the complex conjugate of $W(q)$, and their magnitudes are equal. For $b = k + 1/2$, therefore, the magnitudes contributed to bins $k$ and $k+1$ are equal. The relation applies to the isolated component for the Hann window used by the spectrum, as it does for other real windows. The observed square-wave spectrum contains the contributions of all its components; the comparison is centred on the resolved fundamental.

Let the frequency produced by the generator differ from its nominal value by a fractional amount $epsilon_g$, including the timer division, and let the actual sampling rate differ from its labelled value by $epsilon_s$. The true position in bins is then

$ b = 31.5 (1 + epsilon_g)/(1 + epsilon_s). $

Consequently the displacement from the half-bin position is exactly

$ delta = 31.5 (epsilon_g - epsilon_s)/(1 + epsilon_s). $

Near equality, a relative difference of one part in a thousand displaces the fundamental by about 0.0315 of a bin. The test compares the magnitudes at two fixed positions, rather than requiring the spectrum to assign the tone a new integer bin number. The displayed peak can remain in the neighbourhood of the same bins while their relative heights change.

In the general case an unaliased component of true frequency $F$ lies at the continuous bin position $N F / F_s$. If the spectrum is labelled using the nominal sampling rate $F_0$, its corresponding frequency on the displayed scale is $F F_0/F_s$, before rounding to a bin. An independent generator thus permits examination of the ratio of the two clocks. Determining an absolute interval of time is a separate operation: multiplying both clock frequencies by the same factor preserves their ratio and the sampled positions.

= Control and presentation

== The sequence state

The state of the experiment consists principally of the current table index `cur`, the elapsed tick count `tk`, and the flags `wt`, `pa` and `dn`, which represent waiting, pause and completion. The function `go` selects a new table entry, clears the elapsed count, sets the tone, and produces its serial and graphical descriptions. It enters the waiting state at the first step and whenever two successive records have different sampling rates. In this way the change that the observer must make to the instrument is inferred from the data in the experiment table.

The SDK timer schedules `poll` twenty times per second. `DW`, the duration of a step in seconds, is 12, and `TPS`, the number of callback intervals in a second, is 20. The count reaches `DW * TPS`, or 240, before the next step is selected. It advances during ordinary running, separately from the hardware timer which produces the signal. Pressing the button in the waiting state starts the timed part of the step. Subsequent short presses alternate between run and pause. A press reaching twenty callback intervals advances the table index; when an advance would pass the last entry, `go` stops the tone and marks the sequence as complete. A short press then selects the first entry again.

`hd` records the duration of the button press in callback intervals. A short press is interpreted on release and a long press at the threshold. Until the input has first been observed in the released state, the `up` flag keeps it from being interpreted as an intentional press. The button serves as the single control for the apparatus.

The two timing procedures have distinct purposes. Timer interrupts establish the periods of the reference wave, whereas the SDK callback establishes the progress of the experiment. Waiting for the observer, refreshing the screen, and holding a step in view are operations on the latter procedure. The configured tone continues to run throughout the waiting and paused states.

== The display

The SSD1306 display is 128 pixels wide and 64 pixels high. Its eight pages each contain 128 bytes, one byte to a vertical group of eight pixels. The array `fb` mirrors these 1024 bytes. `put` writes a row of sixteen characters by copying eight bytes from the font for each character to the corresponding page. The font has one glyph for each ASCII character from 32 to 126. Rows are padded with spaces; each update replaces the whole text of the screen.

The routines `as`, `an` and `ac` append a string, an integer and a character to the line being prepared. `an` obtains decimal digits by successive division by ten and takes a field width and a padding character. In `draw`, the displayed tone is produced by dividing the stored frequency by 100 and printing the remainder with two digits. A predicted line is printed to a tenth of a hertz. `report` uses the full hundredth-of-a-hertz representation and prints five harmonic orders, compared with three on the screen. The special half-bin step replaces the harmonic listing with the pair of frequencies to be examined.

Communication with the OLED is by software I2C. `hi` releases a line, allowing its pull-up to bring it high; `lo` drives it low. `i2w` transmits the eight bits of a byte in order from the most significant and samples the acknowledgement. `oinit` tries GPIO12 and GPIO14 in one order and then the other, sending the write address of the display in each case. The order which answers is retained. `flush` selects the full column and page ranges and writes the contents of `fb` as display data.

The serial interface is initialised at 115200 baud. The two forms of presentation receive their numbers by separate formatting procedures applied to the same experiment record. The association of a tone with its expected lines does not reside in a set of prepared screen pictures or text transcripts. It is constructed afresh by arithmetic whenever the record is presented.

= The firmware image

The firmware uses the ESP8266 NONOS SDK and the Xtensa LX106 compiler. `Makefile` links `main.c` using the SDK's libraries and linker script, and `esptool` converts the resulting ELF file into two binary segments for addresses `0x00000` and `0x10000`. The firmware registers the RF calibration, PHY data and system parameter areas at `0x3fb000`, `0x3fc000` and `0x3fd000` respectively, at the end of the 4 MiB flash. The flash target writes the SDK's initialisation data to the PHY area along with the two code segments at their addresses.

== The image checker

The distribution also contains `radchk.c`, a host program concerned with the image of the receiving instrument rather than that of the signal generator. A signed GC-03 Rad Pro image is an ordered sequence of bytes whose interpretation depends upon the firmware slot in the device. Its length determines where the settings area begins. The program obtains the initial stack pointer and reset vector from the start of the image, the settings address and size from offsets `0x20` and `0x24`, and the stored cyclic redundancy check from its last four bytes.

`rd` interprets a sequence of four successive bytes as a little-endian 32-bit integer. With $B$ as the start of the firmware slot, $n$ as the size of the image, $s$ as the stored settings address and $p$ as the size of the settings area, the required relations are

$ s = B + n, quad d = s + p, $

where $B$ is `0x08006000` and $d$ is the datalog address. For the two slot sizes used on the GC-03 the addresses, with a 4 KiB settings page, are

```
slot          states base       datalog base
0x0e000        0x08014000         0x08015000
0x10000        0x08016000         0x08017000
```

The checker also requires the stack pointer to be above `0x20000000` and at most `0x20008000`, and the reset vector to lie in the firmware slot with its low bit set, as required for a Thumb entry point. The size of the settings region and the subsequent datalog address are reported, so that the layout described by one image can be compared with that described by another.

== The cyclic redundancy check

`crc` begins with the all-ones 32-bit state and processes the body of the signed image, excluding the last word containing the stored checksum. For the word-aligned image format, the byte expression

```c
b[(i & ~3) + (3 - (i & 3))]
```

reads each four-byte group in reverse order. Thus a little-endian word is presented to the computation from its most significant byte to its least significant byte. Each byte is exclusive-ORed into the upper eight bits of the state. Eight successive shifts implement reduction by the polynomial whose lower terms are represented by `0x04c11db7`:

$
P(x) &= x^32 + x^26 + x^23 + x^22 + x^16 + x^12 + x^11 \
& quad + x^10 + x^8 + x^7 + x^5 + x^4 + x^2 + x + 1.
$

Each shift multiplies the polynomial representing the state by $x$ over the field of two elements. If the old upper bit is set, the exclusive-OR with `0x04c11db7` performs the corresponding polynomial reduction. The computation finishes with the resulting 32-bit state, which is compared directly with the stored word. It also reports the length of the trailing run of `0xff` bytes preceding the checksum.

The program examines each image independently and combines the results into its exit status. The image checker thereby expresses the relations of the firmware to the addresses and representation expected of it, while the generator expresses the relations of the sensor's sampled signal to its physical frequencies.

= Conclusion

Tuningfork derives a succession of electrical signals from integer descriptions of frequency and calculates the positions of their harmonics at a succession of sampling rates. The generation of the signal, the folding calculation and the presentation of their results are separate operations upon the same experiment record. A change to the record is sufficient to describe a different experiment.

The construction is concerned with relations which can be examined independently of the unknown fields in the surroundings. The harmonic relations arise from the form of the periodic signal; the equivalences between frequencies arise from sampling; the relation of the observed scale to the nominal scale arises from the ratio of the two clocks. The generator provides the means of examining these relations upon the instrument itself.

#strong[Availability.] Tuningfork is written in C and distributed under the GNU General Public License, version 3 only. The distribution contains the ESP8266 firmware, the host image checker, the display font, and the Makefile for their construction.
