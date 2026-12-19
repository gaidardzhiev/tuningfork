/*
 * Copyright (C) 2026 Ivan Gaydardzhiev
 * SPDX-License-Identifier: GPL-3.0-only
 */

#include "ets_sys.h"
#include "osapi.h"
#include "gpio.h"
#include "os_type.h"
#include "user_interface.h"
#include "font.h"

#define ANT 13
#define DW 12
#define TPS 20

typedef struct {
	uint32 f;
	uint16 r;
	uint8 sp;
} St;

static const St st[] = {
	{7750, 1, 0},
	{13250, 1, 0},
	{21750, 1, 0},
	{37750, 1, 0},
	{70000, 1, 0},
	{90000, 1, 0},
	{7875, 1, 1},
	{100000, 10, 0},
	{300000, 10, 0},
	{700000, 10, 0},
	{500000, 20, 0},
	{1500000, 50, 0},
	{4000000, 100, 0},
};

#define NS (sizeof st / sizeof st[0])

static const char *const db[] = {"0", "-10", "-14", "-17", "-19"};
static const partition_item_t pt[] = {
	{SYSTEM_PARTITION_RF_CAL, 0x3fb000, 0x1000},
	{SYSTEM_PARTITION_PHY_DATA, 0x3fc000, 0x1000},
	{SYSTEM_PARTITION_SYSTEM_PARAMETER, 0x3fd000, 0x3000},
};

static os_timer_t tm;
static volatile uint8 lv;
static uint8 fb[1024], sd = 12, sc = 14, ol, cur, wt, pa, dn, dt, rf, up;
static uint16 tk, hd;
static char ln[17];
static uint8 lp;

static void tick(void *a)
{
	lv ^= 1;
	if (lv)
		GPIO_REG_WRITE(GPIO_OUT_W1TS_ADDRESS, 1 << ANT);
	else
		GPIO_REG_WRITE(GPIO_OUT_W1TC_ADDRESS, 1 << ANT);
}

static void ICACHE_FLASH_ATTR hi(uint8 p)
{
	gpio_output_set(0, 0, 0, 1 << p);
	os_delay_us(3);
}

static void ICACHE_FLASH_ATTR lo(uint8 p)
{
	gpio_output_set(0, 1 << p, 1 << p, 0);
	os_delay_us(3);
}

static void ICACHE_FLASH_ATTR i2a(void)
{
	hi(sd);
	hi(sc);
	lo(sd);
	lo(sc);
}

static void ICACHE_FLASH_ATTR i2o(void)
{
	lo(sd);
	hi(sc);
	hi(sd);
}

static uint8 ICACHE_FLASH_ATTR i2w(uint8 b)
{
	uint8 i, k;

	for (i = 0; i < 8; i++, b <<= 1) {
		if (b & 0x80)
			hi(sd);
		else
			lo(sd);
		hi(sc);
		lo(sc);
	}
	hi(sd);
	hi(sc);
	k = !GPIO_INPUT_GET(sd);
	lo(sc);
	return k;
}

static uint8 ICACHE_FLASH_ATTR probe(void)
{
	uint8 k;

	i2a();
	k = i2w(0x78);
	i2o();
	return k;
}

static void ICACHE_FLASH_ATTR cmd(const uint8 *c, uint8 n)
{
	i2a();
	i2w(0x78);
	i2w(0x00);
	while (n--)
		i2w(*c++);
	i2o();
}

static void ICACHE_FLASH_ATTR flush(void)
{
	static const uint8 w[] = {0x21, 0, 127, 0x22, 0, 7};
	uint16 i;

	if (!ol)
		return;
	cmd(w, sizeof w);
	i2a();
	i2w(0x78);
	i2w(0x40);
	for (i = 0; i < sizeof fb; i++)
		i2w(fb[i]);
	i2o();
}

static void ICACHE_FLASH_ATTR oinit(void)
{
	static const uint8 c[] = {0xae, 0xd5, 0x80, 0xa8, 0x3f, 0xd3, 0x00, 0x40, 0x8d, 0x14, 0x20, 0x00, 0xa1, 0xc8, 0xda, 0x12, 0x81, 0xcf, 0xd9, 0xf1, 0xdb, 0x40, 0xa4, 0xa6, 0xaf};

	ol = probe();
	if (!ol) {
		sd = 14;
		sc = 12;
		ol = probe();
	}
	if (ol)
		cmd(c, sizeof c);
	os_printf("oled %s sda %u scl %u\n", ol ? "ok" : "none", sd, sc);
}

static void ICACHE_FLASH_ATTR put(uint8 y)
{
	uint8 x, i, c;
	uint8 *d = fb + y * 128;

	for (x = 0; x < 16; x++) {
		c = x < lp ? ln[x] : ' ';
		if (c < 32 || c > 126)
			c = '?';
		for (i = 0; i < 8; i++)
			*d++ = fnt[c - 32][i];
	}
	lp = 0;
}

static void ICACHE_FLASH_ATTR as(const char *s)
{
	while (*s && lp < 16)
		ln[lp++] = *s++;
}

static void ICACHE_FLASH_ATTR an(uint32 n, uint8 w, char p)
{
	char b[11];
	uint8 i = 0;

	do
		b[i++] = '0' + n % 10;
	while (n /= 10);
	while (w > i && lp < 16) {
		ln[lp++] = p;
		w--;
	}
	while (i && lp < 16)
		ln[lp++] = b[--i];
}

static void ICACHE_FLASH_ATTR ac(char c)
{
	if (lp < 16)
		ln[lp++] = c;
}

static uint32 ICACHE_FLASH_ATTR fold(uint32 f, uint32 fs, uint8 *a)
{
	uint32 m = f % fs;

	*a = f > fs / 2;
	return m > fs / 2 ? fs - m : m;
}

static void ICACHE_FLASH_ATTR draw(void)
{
	const St *s = st + cur;
	uint32 fs = s->r * 100000, e;
	uint8 k, a;

	as("STEP ");
	an(cur + 1, 2, '0');
	ac('/');
	an(NS, 2, '0');
	as(dn ? " END" : wt ? " WAIT" : pa ? " PAUSE" : "");
	put(0);
	as("E spec ");
	an(s->r, 0, 0);
	as("kHz");
	put(1);
	as("TONE ");
	an(s->f / 100, 0, 0);
	ac('.');
	an(s->f % 100, 2, '0');
	as("Hz");
	put(2);
	as("EXPECT       dB");
	put(3);
	if (s->sp) {
		as(" 77.5 = 80.0");
		put(4);
		as(" EQUAL BARS");
		put(5);
		put(6);
	} else {
		for (k = 0; k < 3; k++) {
			e = fold(s->f * (2 * k + 1), fs, &a);
			an(e / 100, 6, ' ');
			ac('.');
			an(e % 100 / 10, 0, 0);
			as(k ? (k == 1 ? "  -10" : "  -14") : "    0");
			as(a ? " A" : "");
			put(4 + k);
		}
	}
	if (dn)
		as("FLASH: RESTART");
	else if (wt)
		as("SET GC03, FLASH");
	else if (pa)
		as("FLASH: RESUME");
	else {
		as("NEXT ");
		an(DW - tk / TPS, 2, ' ');
		as("s HOLD:SKIP");
	}
	put(7);
	flush();
}

static void ICACHE_FLASH_ATTR report(void)
{
	const St *s = st + cur;
	uint32 fs = s->r * 100000, e;
	uint8 k, a;

	os_printf("\nstep %u/%u  gc03: E spec at %u kHz\ntone %u.%02u Hz  square, odd harmonics\n", cur + 1, NS, s->r, s->f / 100, s->f % 100);
	if (s->sp) {
		os_printf("expect: bars at 77.5 and 80.0 Hz of equal height\n");
		return;
	}
	for (k = 0; k < 5; k++) {
		e = fold(s->f * (2 * k + 1), fs, &a);
		os_printf("  h%u  %u.%02u Hz  %s dB%s\n", 2 * k + 1, e / 100, e % 100, db[k], a ? "  (alias)" : "");
	}
}

static void ICACHE_FLASH_ATTR tone(uint32 f)
{
	RTC_REG_WRITE(FRC1_LOAD_ADDRESS, (4000000000u + f / 2) / f);
	ETS_FRC1_INTR_ENABLE();
}

static void ICACHE_FLASH_ATTR quiet(void)
{
	ETS_FRC1_INTR_DISABLE();
	GPIO_REG_WRITE(GPIO_OUT_W1TC_ADDRESS, 1 << ANT);
	lv = 0;
}

static void ICACHE_FLASH_ATTR go(uint8 i)
{
	if (i >= NS) {
		dn = 1;
		quiet();
		os_printf("\ndone\n");
		draw();
		return;
	}
	wt = !i || st[i].r != st[i - 1].r;
	cur = i;
	tk = 0;
	pa = 0;
	tone(st[i].f);
	report();
	draw();
}

static void ICACHE_FLASH_ATTR poll(void *a)
{
	uint8 b = !GPIO_INPUT_GET(0);

	if (!up) {
		if (!b) {
			up = 1;
			os_printf("button ready\n");
		}
		b = 0;
	}
	if (b) {
		if (!hd)
			os_printf("button down\n");
		if (++hd == TPS && !dn) {
			os_printf("button hold: skip\n");
			go(cur + 1);
		}
		return;
	}
	if (hd && hd < TPS) {
		os_printf("button press\n");
		if (dn) {
			dn = 0;
			go(0);
		} else if (wt)
			wt = 0;
		else
			pa ^= 1;
		dt = 1;
	}
	hd = 0;
	if (!pa && !wt && !dn && ++tk >= DW * TPS) {
		go(cur + 1);
		return;
	}
	if (dt || ++rf >= TPS) {
		rf = 0;
		dt = 0;
		draw();
	}
}

static void ICACHE_FLASH_ATTR start(void)
{
	oinit();
	RTC_REG_WRITE(FRC1_CTRL_ADDRESS, BIT6 | BIT7);
	ETS_FRC_TIMER1_INTR_ATTACH(tick, NULL);
	TM1_EDGE_INT_ENABLE();
	go(0);
	os_timer_setfn(&tm, poll, NULL);
	os_timer_arm(&tm, 1000 / TPS, 1);
}

void ICACHE_FLASH_ATTR user_pre_init(void)
{
	if (!system_partition_table_regist(pt, sizeof pt / sizeof pt[0], FLASH_SIZE_32M_MAP_512_512))
		while (1)
			;
}

void ICACHE_FLASH_ATTR user_init(void)
{
	uart_div_modify(0, UART_CLK_FREQ / 115200);
	wifi_set_opmode_current(NULL_MODE);
	PIN_FUNC_SELECT(PERIPHS_IO_MUX_MTCK_U, FUNC_GPIO13);
	PIN_FUNC_SELECT(PERIPHS_IO_MUX_MTDI_U, FUNC_GPIO12);
	PIN_FUNC_SELECT(PERIPHS_IO_MUX_MTMS_U, FUNC_GPIO14);
	PIN_FUNC_SELECT(PERIPHS_IO_MUX_GPIO0_U, FUNC_GPIO0);
	PIN_PULLUP_EN(PERIPHS_IO_MUX_MTDI_U);
	PIN_PULLUP_EN(PERIPHS_IO_MUX_MTMS_U);
	gpio_output_set(0, 1 << ANT, 1 << ANT, 1 << 0);
	system_init_done_cb(start);
}
