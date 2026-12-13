#ifndef CHORDLIKE_LIVE_DLM_UI_H
#define CHORDLIKE_LIVE_DLM_UI_H
#include <stdint.h>
#include <stdbool.h>
#include <stddef.h>
#ifdef __cplusplus
extern "C" {
#endif
/* Exports from src/live_editor.dlm. */
void *live_ui_create(size_t parent);
size_t live_ui_handle(void *editor);
void live_ui_resize(void *editor, size_t width, size_t height);
void live_ui_draw(void *editor, double *normalized_values, size_t count);
void live_ui_preset_status(void *editor, uint32_t status);
bool live_ui_meter_tick(void *editor, double left_rms, double right_rms, double seconds);
void live_ui_draw_page(void *editor, double *normalized_values, size_t count, uint32_t page);
int32_t live_ui_tab_at(size_t x, size_t y, size_t width, size_t height);
int32_t live_ui_page_hit(uint32_t page, size_t x, size_t y, size_t width, size_t height);
int32_t live_ui_hit(size_t x, size_t y, size_t width, size_t height);
double live_ui_slider_value(size_t x, size_t width, size_t parameter_index);
void live_ui_destroy(void *editor);
#ifdef __cplusplus
}
#endif
#endif
