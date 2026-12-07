/*
 * EMU8086 Virtual Speaker — soft sine tones (not Windows Beep).
 * Ports in C:\EMU8086\emu8086.io:
 *   0x110 = command  (1=play, cleared to 0 when done)
 *   0x111-0x112 = freq Hz
 *   0x113-0x114 = duration ms
 */
#include <windows.h>
#include <mmsystem.h>
#include <stdio.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>

#pragma comment(lib, "winmm.lib")

#define IO_PATH "C:\\EMU8086\\emu8086.io"
#define PORT_CMD  0x110
#define PORT_FREQ 0x111
#define PORT_DUR  0x113
#define IO_SIZE   65536
#define SAMPLE_RATE 44100
#define PI 3.14159265358979323846

#ifndef M_PI
#define M_PI PI
#endif

static void ensure_io(void) {
    HANDLE h = CreateFileA(IO_PATH, GENERIC_READ | GENERIC_WRITE,
                           FILE_SHARE_READ | FILE_SHARE_WRITE,
                           NULL, OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, NULL);
    if (h == INVALID_HANDLE_VALUE) return;
    LARGE_INTEGER sz;
    if (GetFileSizeEx(h, &sz) && sz.QuadPart < IO_SIZE) {
        sz.QuadPart = IO_SIZE;
        SetFilePointerEx(h, sz, NULL, FILE_BEGIN);
        SetEndOfFile(h);
    }
    CloseHandle(h);
}

static int read_byte(long port, unsigned char *out) {
    HANDLE h = CreateFileA(IO_PATH, GENERIC_READ,
                           FILE_SHARE_READ | FILE_SHARE_WRITE,
                           NULL, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL);
    DWORD n = 0;
    LARGE_INTEGER pos;
    if (h == INVALID_HANDLE_VALUE) return 0;
    pos.QuadPart = port;
    SetFilePointerEx(h, pos, NULL, FILE_BEGIN);
    if (!ReadFile(h, out, 1, &n, NULL) || n != 1) { CloseHandle(h); return 0; }
    CloseHandle(h);
    return 1;
}

static int write_byte(long port, unsigned char v) {
    HANDLE h = CreateFileA(IO_PATH, GENERIC_WRITE,
                           FILE_SHARE_READ | FILE_SHARE_WRITE,
                           NULL, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL);
    DWORD n = 0;
    LARGE_INTEGER pos;
    if (h == INVALID_HANDLE_VALUE) return 0;
    pos.QuadPart = port;
    SetFilePointerEx(h, pos, NULL, FILE_BEGIN);
    WriteFile(h, &v, 1, &n, NULL);
    CloseHandle(h);
    return n == 1;
}

static unsigned short read_word(long port) {
    unsigned char lo = 0, hi = 0;
    read_byte(port, &lo);
    read_byte(port + 1, &hi);
    return (unsigned short)(lo | (hi << 8));
}

/* Soft sine + 2nd harmonic, piano-ish envelope */
static int play_tone(unsigned freq, unsigned dur_ms) {
    HWAVEOUT hwo = NULL;
    WAVEFORMATEX wfx;
    WAVEHDR hdr;
    short *pcm = NULL;
    unsigned n, i, attack, release;
    double phase = 0.0, step;
    MMRESULT mr;
    DWORD bytes;

    memset(&wfx, 0, sizeof(wfx));
    wfx.wFormatTag = WAVE_FORMAT_PCM;
    wfx.nChannels = 1;
    wfx.nSamplesPerSec = SAMPLE_RATE;
    wfx.wBitsPerSample = 16;
    wfx.nBlockAlign = 2;
    wfx.nAvgBytesPerSec = SAMPLE_RATE * 2;

    n = (SAMPLE_RATE * dur_ms) / 1000;
    if (n < 64) n = 64;
    bytes = n * 2;
    pcm = (short *)malloc(bytes);
    if (!pcm) return 0;

    step = 2.0 * M_PI * (double)freq / (double)SAMPLE_RATE;
    attack = SAMPLE_RATE / 80;          /* ~12ms attack */
    release = SAMPLE_RATE / 12;         /* ~80ms release */
    if (attack > n / 4) attack = n / 4;
    if (release > n / 2) release = n / 2;

    for (i = 0; i < n; i++) {
        double env = 1.0;
        double s, sample;
        if (i < attack)
            env = (double)i / (double)attack;
        else if (i > n - release)
            env = (double)(n - i) / (double)release;

        /* soft decay while held */
        env *= 0.85 + 0.15 * (1.0 - (double)i / (double)n);

        s = sin(phase) + 0.28 * sin(phase * 2.0) + 0.10 * sin(phase * 3.0);
        sample = s * env * 0.35;        /* comfortable volume, not harsh */
        if (sample > 1.0) sample = 1.0;
        if (sample < -1.0) sample = -1.0;
        pcm[i] = (short)(sample * 28000.0);
        phase += step;
        if (phase > 2.0 * M_PI) phase -= 2.0 * M_PI;
    }

    mr = waveOutOpen(&hwo, WAVE_MAPPER, &wfx, 0, 0, CALLBACK_NULL);
    if (mr != MMSYSERR_NOERROR) {
        free(pcm);
        return 0;
    }

    memset(&hdr, 0, sizeof(hdr));
    hdr.lpData = (LPSTR)pcm;
    hdr.dwBufferLength = bytes;
    hdr.dwFlags = 0;

    waveOutPrepareHeader(hwo, &hdr, sizeof(hdr));
    waveOutWrite(hwo, &hdr, sizeof(hdr));

    while (!(hdr.dwFlags & WHDR_DONE))
        Sleep(5);

    waveOutUnprepareHeader(hwo, &hdr, sizeof(hdr));
    waveOutClose(hwo);
    free(pcm);
    return 1;
}

int main(void) {
    AllocConsole();
    SetConsoleTitleA("EMU8086 Virtual Speaker");
    ensure_io();
    printf("Virtual Speaker ready (sine tones).\n");
    printf("IO: %s\n", IO_PATH);
    printf("Keep this window open while piano runs.\n\n");

    for (;;) {
        unsigned char cmd = 0;
        if (!read_byte(PORT_CMD, &cmd)) {
            Sleep(15);
            continue;
        }
        if (cmd == 1) {
            unsigned short freq = read_word(PORT_FREQ);
            unsigned short dur  = read_word(PORT_DUR);
            if (freq < 40) freq = 40;
            if (freq > 4000) freq = 4000;
            if (dur < 80) dur = 80;
            if (dur > 1500) dur = 1500;

            /* clear command FIRST so emu doesn't re-trigger while we play */
            write_byte(PORT_CMD, 0);

            printf(">> %u Hz  %u ms\n", freq, dur);
            fflush(stdout);
            if (!play_tone(freq, dur))
                printf("   (audio failed)\n");
            else
                printf("   ok\n");
            fflush(stdout);
        } else if (cmd == 0xFF) {
            printf("Speaker exit.\n");
            break;
        }
        Sleep(8);
    }
    return 0;
}
