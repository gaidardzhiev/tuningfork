/*
 * Copyright (C) 2026 Ivan Gaydardzhiev
 * SPDX-License-Identifier: GPL-3.0-only
 */

#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>

#define FB 0x08006000u
#define RB 0x20000000u
#define RE 0x20008000u

static uint32_t rd(unsigned char *b, long o)
{
	return b[o] | b[o + 1] << 8 | b[o + 2] << 16 | (uint32_t)b[o + 3] << 24;
}

static uint32_t crc(unsigned char *b, long n)
{
	uint32_t c = 0xffffffff;
	long i;
	int k;

	for (i = 0; i < n; i++) {
		c ^= (uint32_t)b[(i & ~3) + (3 - (i & 3))] << 24;
		for (k = 0; k < 8; k++)
			c = c & 0x80000000 ? c << 1 ^ 0x04c11db7 : c << 1;
	}
	return c;
}

static int chk(char *p)
{
	FILE *f;
	unsigned char *b;
	long n, e, u;
	uint32_t sp, rv, sb, ss, cs, cc;
	int bad = 0;

	f = fopen(p, "rb");
	if (!f) {
		perror(p);
		return 1;
	}
	fseek(f, 0, SEEK_END);
	n = ftell(f);
	rewind(f);
	b = malloc(n);
	if (!b || fread(b, 1, n, f) != (size_t)n || n < 0x100) {
		fprintf(stderr, "%s: read error\n", p);
		return 1;
	}
	fclose(f);
	sp = rd(b, 0);
	rv = rd(b, 4);
	sb = rd(b, 0x20);
	ss = rd(b, 0x24);
	cs = rd(b, n - 4);
	cc = crc(b, n - 4);
	for (e = n - 4; e > 0 && b[e - 1] == 0xff; e--)
		;
	u = n - 4 - e;
	printf("%s\n", p);
	printf("  size          0x%05lx (%ld)\n", n, n);
	printf("  slot end      0x%08lx\n", FB + n);
	printf("  stack top     0x%08x %s\n", sp, sp > RB && sp <= RE ? "ok" : "BAD");
	printf("  reset vector  0x%08x %s\n", rv, rv & 1 && rv >= FB && rv < FB + n ? "ok" : "BAD");
	printf("  states base   0x%08x %s\n", sb, sb == FB + n ? "ok, right after slot" : "BAD");
	printf("  states size   0x%05x\n", ss);
	printf("  datalog base  0x%08x\n", sb + ss);
	printf("  crc stored    0x%08x\n", cs);
	printf("  crc computed  0x%08x %s\n", cc, cc == cs ? "ok" : "BAD");
	printf("  free (0xff)   %ld bytes\n", u);
	bad |= !(sp > RB && sp <= RE);
	bad |= !(rv & 1 && rv >= FB && rv < FB + n);
	bad |= sb != FB + n;
	bad |= cc != cs;
	free(b);
	return bad;
}

int main(int c, char **v)
{
	int i, r = 0;

	if (c < 2) {
		fprintf(stderr, "usage: radchk file.bin ...\n");
		return 2;
	}
	for (i = 1; i < c; i++)
		r |= chk(v[i]);
	puts(r ? "RESULT: PROBLEM FOUND, DO NOT FLASH" : "RESULT: all checks passed");
	return r;
}
