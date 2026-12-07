/*
 * Terminal Piano — press keys in this console, hear soft sine notes.
 *
 * Build:
 *   gcc -O2 -o terminal_piano.exe terminal_piano.c -lwinmm
 * Run:
 *   terminal_piano.exe
 *
 * White: A S D F G H J K
 * Black: W E   T Y U
 * Also:  Z X C V B N M  (lower octave)
 * ESC quit
 */
#include <windows.h>
#include <mmsystem.h>
#include <stdio.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>

#pragma comment(lib, "winmm.lib")

#define SAMPLE_RATE 44100
#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

typedef struct {
    int vk;
    unsigned freq;
    const char *name;
    int held;
} NoteKey;

static NoteKey keys[] = {
    /* lower octave white/black-ish on Z row + numbers feel */
    { 'Z', 131, "C3", 0 },
    { 'X', 147, "D3", 0 },
    { 'C', 165, "E3", 0 },
    { 'V', 175, "F3", 0 },
    { 'B', 196, "G3", 0 },
    { 'N', 220, "A3", 0 },
    { 'M', 247, "B3", 0 },

    /* classic mid octave */
    { 'A', 262, "C4", 0 },
    { 'W', 277, "C#4", 0 },
    { 'S', 294, "D4", 0 },
    { 'E', 311, "D#4", 0 },
    { 'D', 330, "E4", 0 },
    { 'F', 349, "F4", 0 },
    { 'T', 370, "F#4", 0 },
    { 'G', 392, "G4", 0 },
    { 'Y', 415, "G#4", 0 },
    { 'H', 440, "A4", 0 },
    { 'U', 466, "A#4", 0 },
    { 'J', 494, "B4", 0 },
    { 'K', 523, "C5", 0 },
};
static const int NKEYS = (int)(sizeof(keys) / sizeof(keys[0]));

static CRITICAL_SECTION g_cs;
static HANDLE g_audio_thread;
static volatile int g_run = 1;
static volatile unsigned g_req_freq = 0;
static volatile unsigned g_req_dur = 0;
static volatile int g_req_id = 0;
static int g_done_id = 0;

static int play_tone_sync(unsigned freq, unsigned dur_ms) {
    HWAVEOUT hwo = NULL;
    WAVEFORMATEX wfx;
    WAVEHDR hdr;
    short *pcm;
    unsigned n, i, attack, release;
    double phase = 0.0, step;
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
    bytes = n * sizeof(short);
    pcm = (short *)malloc(bytes);
    if (!pcm) return 0;

    step = 2.0 * M_PI * (double)freq / (double)SAMPLE_RATE;
    attack = SAMPLE_RATE / 90;
    release = SAMPLE_RATE / 10;
    if (attack > n / 4) attack = n / 4;
    if (release > n / 2) release = n / 2;

    for (i = 0; i < n; i++) {
        double env = 1.0, s, sample;
        if (i < attack) env = (double)i / (double)attack;
        else if (i > n - release) env = (double)(n - i) / (double)release;
        env *= 0.88 + 0.12 * (1.0 - (double)i / (double)n);
        s = sin(phase) + 0.25 * sin(2.0 * phase) + 0.08 * sin(3.0 * phase);
        sample = s * env * 0.32;
        if (sample > 1.0) sample = 1.0;
        if (sample < -1.0) sample = -1.0;
        pcm[i] = (short)(sample * 28000.0);
        phase += step;
        if (phase > 2.0 * M_PI) phase -= 2.0 * M_PI;
    }

    if (waveOutOpen(&hwo, WAVE_MAPPER, &wfx, 0, 0, CALLBACK_NULL) != MMSYSERR_NOERROR) {
        free(pcm);
        return 0;
    }
    memset(&hdr, 0, sizeof(hdr));
    hdr.lpData = (LPSTR)pcm;
    hdr.dwBufferLength = bytes;
    waveOutPrepareHeader(hwo, &hdr, sizeof(hdr));
    waveOutWrite(hwo, &hdr, sizeof(hdr));
    while (!(hdr.dwFlags & WHDR_DONE)) Sleep(4);
    waveOutUnprepareHeader(hwo, &hdr, sizeof(hdr));
    waveOutClose(hwo);
    free(pcm);
    return 1;
}

static DWORD WINAPI audio_thread(LPVOID arg) {
    (void)arg;
    while (g_run) {
        unsigned freq = 0, dur = 0;
        int id = 0;
        EnterCriticalSection(&g_cs);
        if (g_req_id != g_done_id) {
            freq = g_req_freq;
            dur = g_req_dur;
            id = g_req_id;
        }
        LeaveCriticalSection(&g_cs);
        if (id != 0 && id != g_done_id) {
            play_tone_sync(freq, dur);
            EnterCriticalSection(&g_cs);
            g_done_id = id;
            LeaveCriticalSection(&g_cs);
        } else {
            Sleep(5);
        }
    }
    return 0;
}

static void queue_note(unsigned freq, unsigned dur) {
    EnterCriticalSection(&g_cs);
    g_req_freq = freq;
    g_req_dur = dur;
    g_req_id += 1;
    LeaveCriticalSection(&g_cs);
}

static void draw_ui(const char *playing) {
    HANDLE h = GetStdHandle(STD_OUTPUT_HANDLE);
    COORD home = {0, 0};
    DWORD written;
    SetConsoleCursorPosition(h, home);
    printf("==========  TERMINAL PIANO  ==========\n");
    printf("Press keys here. ESC = quit\n\n");
    printf("      W E     T Y U\n");
    printf("    A S D F G H J K\n");
    printf("    Z X C V B N M     (lower)\n\n");
    printf("Playing: %-8s\n", playing && playing[0] ? playing : "(press a key)");
    printf("======================================\n");
    fflush(stdout);
}

int main(void) {
    HANDLE hout = GetStdHandle(STD_OUTPUT_HANDLE);
    DWORD mode = 0;
    int i;
    const char *now = "";

    SetConsoleTitleA("Terminal Piano");
    GetConsoleMode(hout, &mode);
    SetConsoleMode(hout, mode | ENABLE_VIRTUAL_TERMINAL_PROCESSING);
    /* hide cursor */
    { CONSOLE_CURSOR_INFO ci; GetConsoleCursorInfo(hout, &ci); ci.bVisible = FALSE; SetConsoleCursorInfo(hout, &ci); }

    InitializeCriticalSection(&g_cs);
    g_audio_thread = CreateThread(NULL, 0, audio_thread, NULL, 0, NULL);

    system("cls");
    draw_ui("");

    while (1) {
        if (GetAsyncKeyState(VK_ESCAPE) & 0x8000)
            break;

        for (i = 0; i < NKEYS; i++) {
            int down = (GetAsyncKeyState(keys[i].vk) & 0x8000) != 0;
            if (down && !keys[i].held) {
                keys[i].held = 1;
                now = keys[i].name;
                queue_note(keys[i].freq, 380);
                draw_ui(now);
            } else if (!down) {
                keys[i].held = 0;
            }
        }
        Sleep(8);
    }

    g_run = 0;
    WaitForSingleObject(g_audio_thread, 2000);
    CloseHandle(g_audio_thread);
    DeleteCriticalSection(&g_cs);
    printf("\nPiano closed.\n");
    return 0;
}
