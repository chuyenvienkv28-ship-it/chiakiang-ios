// Lớp C mỏng giữa libchiaki và Swift. Chỉ dùng kiểu đơn giản để Swift import dễ dàng.
#ifndef CHIAKI_SHIM_H
#define CHIAKI_SHIM_H

#include <stdint.h>
#include <stdbool.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct ck_session ck_session;
typedef struct ck_regist ck_regist;

typedef struct {
	void *user;
	// Trả về false nếu không giải mã được -> libchiaki sẽ xin keyframe mới
	bool (*video_frame)(const uint8_t *buf, size_t size, int32_t frames_lost, bool recovered, void *user);
	void (*audio_config)(uint32_t channels, uint32_t rate, void *user);
	// pcm xen kẽ (interleaved) int16, `frames` = số mẫu trên mỗi kênh
	void (*audio_frame)(const int16_t *pcm, size_t frames, void *user);
	void (*connected)(void *user);
	void (*login_pin_request)(bool pin_incorrect, void *user);
	void (*rumble)(uint8_t left, uint8_t right, void *user);
	void (*quit)(int reason, const char *reason_str, bool is_error, void *user);
	void (*log)(int level, const char *msg, void *user);
} ck_callbacks;

typedef struct {
	const char *host;
	bool ps5;
	const uint8_t *regist_key; // 16 byte
	const uint8_t *morning;    // 16 byte, "rp_key" lấy được khi đăng ký
	uint32_t resolution;     // 1=360p 2=540p 3=720p 4=1080p
	uint32_t fps;            // 30 hoặc 60
	uint32_t bitrate;        // kbps, 0 = mặc định theo preset
	bool hevc;               // H.265 (chỉ PS5 / PS4 Pro)
} ck_connect_params;

void ck_global_init(void);

ck_session *ck_session_create(const ck_connect_params *params, const ck_callbacks *cb, int *err_out);
int  ck_session_start(ck_session *s);
void ck_session_stop(ck_session *s);      // báo dừng, không chặn
void ck_session_destroy(ck_session *s);   // join + giải phóng (gọi từ thread nền)
void ck_session_set_pin(ck_session *s, const char *pin);
void ck_session_request_idr(ck_session *s);
void ck_session_go_home(ck_session *s);
void ck_session_set_controller(ck_session *s, uint32_t buttons, uint8_t l2, uint8_t r2,
                               int16_t lx, int16_t ly, int16_t rx, int16_t ry);

// Nút bấm (khớp ChiakiControllerButton)
enum {
	CK_BTN_CROSS = 1 << 0, CK_BTN_MOON = 1 << 1, CK_BTN_BOX = 1 << 2, CK_BTN_PYRAMID = 1 << 3,
	CK_BTN_DPAD_LEFT = 1 << 4, CK_BTN_DPAD_RIGHT = 1 << 5, CK_BTN_DPAD_UP = 1 << 6, CK_BTN_DPAD_DOWN = 1 << 7,
	CK_BTN_L1 = 1 << 8, CK_BTN_R1 = 1 << 9, CK_BTN_L3 = 1 << 10, CK_BTN_R3 = 1 << 11,
	CK_BTN_OPTIONS = 1 << 12, CK_BTN_SHARE = 1 << 13, CK_BTN_TOUCHPAD = 1 << 14, CK_BTN_PS = 1 << 15
};

// Đăng ký (pairing) với máy PlayStation bằng mã PIN 8 chữ số
typedef void (*ck_regist_cb)(bool success, const uint8_t *regist_key, const uint8_t *rp_key,
                             const char *nickname, void *user);

ck_regist *ck_regist_start(const char *host, bool ps5, const uint8_t *psn_account_id, uint32_t pin,
                           ck_regist_cb cb, void *user);
void ck_regist_destroy(ck_regist *r);

#ifdef __cplusplus
}
#endif
#endif
