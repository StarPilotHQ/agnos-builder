#include <assert.h>
#include <stdio.h>

static FILE *mock_open(const char *path, const char *mode);
#define fopen mock_open
#define main qcom_wifi_main
#include "../userspace/qcom_wifi.c"
#undef main
#undef fopen

static int board_error, fallback_error;
static FILE *mock_open(const char *path, const char *mode) {
  assert(!strcmp(mode, "r"));
  errno = !strcmp(path, "/firmware/image/bdwlan.bin") ? fallback_error : board_error;
  return errno ? NULL : stdin;
}

int main(void) {
  char path[64];
  assert(open_board_data(path, 0) && !strcmp(path, "/usr/comma/wlan/bdwlan.b00"));
  assert(open_board_data(path, 1) && !strcmp(path, "/usr/comma/wlan/bdwlan.b01"));
  assert(open_board_data(path, 8) && !strcmp(path, "/usr/comma/wlan/bdwlan.b08"));
  board_error = ENOENT;
  assert(open_board_data(path, 8) && !strcmp(path, "/firmware/image/bdwlan.bin"));
  fallback_error = ENOENT;
  assert(!open_board_data(path, 8) && errno == ENOENT);
  board_error = EACCES;
  assert(!open_board_data(path, 8) && errno == EACCES);
}
