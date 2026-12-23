/* Auto-generated header for rata_shell.dll */

#ifndef RATA_SHELL_H
#define RATA_SHELL_H

#pragma once

#include <stdarg.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdlib.h>
#include <stdint.h>
#include <stddef.h>

#define RataRATA_INIT_LOG_FILE 1

#define RataRATA_INIT_LOG_DEBUG 2

#define RataMOD_SHIFT 1

#define RataMOD_CTRL 2

#define RataMOD_ALT 4

#define RataMOD_WIN 8

#define RataSESSION_MAGIC 1380013121

#define RataATTR_BOLD 1

#define RataATTR_DIM 2

#define RataATTR_ITALIC 4

#define RataATTR_UNDERLINE 8

#define RataATTR_BLINK 16

#define RataATTR_REVERSE 32

#define RataATTR_HIDDEN 64

#define RataATTR_STRIKE 128

#define RataDEFAULT_FLAG 2147483648

typedef struct RataOption_RataBellCb RataOption_RataBellCb;

typedef struct RataOption_RataClipboardCb RataOption_RataClipboardCb;

typedef struct RataOption_RataExitCb RataOption_RataExitCb;

typedef struct RataOption_RataRenderCb RataOption_RataRenderCb;

typedef struct RataOption_RataTitleCb RataOption_RataTitleCb;

typedef int32_t RataRataResult;

typedef struct {
  const uint8_t *shell_path_utf8;
  uintptr_t shell_path_len;
  const uint8_t *shell_args_utf8;
  uintptr_t shell_args_len;
  const uint8_t *cwd_utf8;
  uintptr_t cwd_len;
  const uint8_t *env_utf8;
  uintptr_t env_len;
  uint16_t cols;
  uint16_t rows;
  uint32_t scrollback;
  uint32_t flags;
} RataRataSpawnOptions;

typedef void *RataRataSession;

#define RataRATA_OK 0

#define RataRATA_ERR_INVALID -1

#define RataRATA_ERR_ARG -2

#define RataRATA_ERR_STATE -3

#define RataRATA_ERR_OS -4

#define RataRATA_ERR_IO -5

#define RataRATA_ERR_PANIC -99

RataRataResult rata_init(uint32_t flags);

void rata_shutdown(void);

const uint8_t *rata_version(void);

uintptr_t rata_last_error_message(uint8_t *buf, uintptr_t cap);

RataRataResult rata_session_create(const RataRataSpawnOptions *opts, RataRataSession *out_handle);

RataRataResult rata_session_destroy(RataRataSession handle);

RataRataResult rata_session_set_callbacks(RataRataSession handle,
                                          RataOption_RataRenderCb on_render,
                                          RataOption_RataExitCb on_exit,
                                          RataOption_RataBellCb on_bell,
                                          RataOption_RataTitleCb on_title,
                                          void *user);

RataRataResult rata_session_start(RataRataSession handle);

RataRataResult rata_session_resize(RataRataSession handle, uint16_t cols, uint16_t rows);

RataRataResult rata_session_send_text(RataRataSession handle, const uint8_t *utf8, uintptr_t len);

RataRataResult rata_session_send_key(RataRataSession handle, uint32_t vk, uint32_t mods);

RataRataResult rata_session_request_render(RataRataSession handle);

RataRataResult rata_session_terminate(RataRataSession handle, uint32_t timeout_ms);

int32_t rata_session_is_alive(RataRataSession handle);

RataRataResult rata_session_get_size(RataRataSession handle,
                                     uint16_t *out_cols,
                                     uint16_t *out_rows);

uintptr_t rata_session_get_title(RataRataSession handle, uint8_t *buf, uintptr_t cap);

RataRataResult rata_session_scroll(RataRataSession handle, int32_t lines);

RataRataResult rata_session_scroll_to_top(RataRataSession handle);

RataRataResult rata_session_scroll_to_bottom(RataRataSession handle);

RataRataResult rata_session_get_scroll_info(RataRataSession handle,
                                            uint32_t *out_offset,
                                            uint32_t *out_max);

RataRataResult rata_session_set_clipboard_callback(RataRataSession handle,
                                                   RataOption_RataClipboardCb cb,
                                                   void *user);

RataRataResult rata_session_clear_history(RataRataSession handle);

RataRataResult rata_session_reset(RataRataSession handle);

/**
 * Returns last child exit code. 0 if still alive (use rata_session_is_alive).
 */
int32_t rata_session_get_exit_code(RataRataSession handle);

/**
 * Returns child Win32 PID (0 if not running).
 */
uint32_t rata_session_get_child_pid(RataRataSession handle);

/**
 * Returns TermMode bit-flags (see TermHost::mode_flags).
 */
uint32_t rata_session_get_mode_flags(RataRataSession handle);

RataRataResult rata_session_selection_start(RataRataSession handle,
                                            uint16_t col,
                                            uint16_t row,
                                            uint8_t kind);

RataRataResult rata_session_selection_extend(RataRataSession handle, uint16_t col, uint16_t row);

RataRataResult rata_session_selection_clear(RataRataSession handle);

/**
 * Resolve hyperlink ID → URI (UTF-8). buf=null/cap=0 returns required len.
 */
uintptr_t rata_session_get_hyperlink(RataRataSession handle,
                                     uint32_t id,
                                     uint8_t *buf,
                                     uintptr_t cap);

RataRataResult rata_session_toggle_vi_mode(RataRataSession handle);

int32_t rata_session_vi_mode_active(RataRataSession handle);

RataRataResult rata_session_vi_motion(RataRataSession handle, uint8_t kind);

/**
 * Regex 검색 — out_col/out_row/out_len 에 매치 정보 채움. 매치 없으면 모두 0.
 */
RataRataResult rata_session_search_next(RataRataSession handle,
                                        const uint8_t *pattern,
                                        uintptr_t pattern_len,
                                        int32_t forward,
                                        uint16_t *out_col,
                                        uint16_t *out_row,
                                        uint16_t *out_len);

/**
 * Get current working directory (last OSC 7 reported by shell).
 * Same protocol as get_text — buf=null/cap=0 returns required length.
 */
uintptr_t rata_session_get_cwd(RataRataSession handle, uint8_t *buf, uintptr_t cap);

/**
 * Get selected text (UTF-8). Returns required bytes (without trailing NUL).
 * If buf == null or cap == 0, returns required size to allocate.
 */
uintptr_t rata_session_selection_get_text(RataRataSession handle, uint8_t *buf, uintptr_t cap);

#endif  /* RATA_SHELL_H */
