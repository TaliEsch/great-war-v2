#include <windows.h>

// No CRT startup, attach work, callbacks or detach cleanup.
extern "C" BOOL WINAPI DllMain(HINSTANCE /*instance*/, DWORD /*reason*/, LPVOID /*reserved*/) {
    return TRUE;
}
