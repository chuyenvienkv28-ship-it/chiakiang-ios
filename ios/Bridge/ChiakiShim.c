// SPDX-License-Identifier: LicenseRef-AGPL-3.0-only-OpenSSL
#include "ChiakiShim.h"

#include <chiaki/common.h>
#include <chiaki/log.h>
#include <chiaki/session.h>
#include <chiaki/regist.h>
#include <chiaki/opusdecoder.h>
#include <chiaki/controller.h>

#include <stdlib.h>
#include <string.h>

struct ck_session {
	ChiakiSession session;
	ChiakiLog log;
	ChiakiOpusDecoder opus;
	ck_callbacks cb;
	bool session_inited;
	bool started;
};

struct ck_regist {
	ChiakiRegist regist;
	ChiakiLog log;
	ck_regist_cb cb;
	void *user;
	char host[256];
	bool started;
};

void ck_global_init(void)
{
	chiaki_lib_init();
}

static void log_cb(ChiakiLogLevel level, const char *msg, void *user)
{
	ck_session *s = user;
	if(s->cb.log)
		s->cb.log((int)level, msg, s->cb.user);
}

static bool video_cb(uint8_t *buf, size_t size, int32_t lost, bool recovered, void *user)
{
	ck_session *s = user;
	return s->cb.video_frame ? s->cb.video_frame(buf, size, lost, recovered, s->cb.user) : true;
}

static void opus_settings_cb(uint32_t channels, uint32_t rate, void *user)
{
	ck_session *s = user;
	if(s->cb.audio_config)
		s->cb.audio_config(channels, rate, s->cb.user);
}

static void opus_frame_cb(int16_t *buf, size_t frames, void *user)
{
	ck_session *s = user;
	if(s->cb.audio_frame)
		s->cb.audio_frame(buf, frames, s->cb.user);
}

static void event_cb(ChiakiEvent *e, void *user)
{
	ck_session *s = user;
	switch(e->type)
	{
		case CHIAKI_EVENT_CONNECTED:
			if(s->cb.connected) s->cb.connected(s->cb.user);
			break;
		case CHIAKI_EVENT_LOGIN_PIN_REQUEST:
			if(s->cb.login_pin_request) s->cb.login_pin_request(e->login_pin_request.pin_incorrect, s->cb.user);
			break;
		case CHIAKI_EVENT_RUMBLE:
			if(s->cb.rumble) s->cb.rumble(e->rumble.left, e->rumble.right, s->cb.user);
			break;
		case CHIAKI_EVENT_QUIT:
			if(s->cb.quit)
				s->cb.quit((int)e->quit.reason, e->quit.reason_str, chiaki_quit_reason_is_error(e->quit.reason), s->cb.user);
			break;
		default:
			break;
	}
}

ck_session *ck_session_create(const ck_connect_params *p, const ck_callbacks *cb, int *err_out)
{
	ck_session *s = calloc(1, sizeof(ck_session));
	if(!s) { if(err_out) *err_out = CHIAKI_ERR_MEMORY; return NULL; }
	s->cb = *cb;
	chiaki_log_init(&s->log, CHIAKI_LOG_ALL & ~CHIAKI_LOG_VERBOSE, log_cb, s);

	ChiakiConnectInfo info;
	memset(&info, 0, sizeof(info));
	info.ps5 = p->ps5;
	info.host = p->host;
	memcpy(info.regist_key, p->regist_key, sizeof(info.regist_key));
	memcpy(info.morning, p->morning, sizeof(info.morning));
	chiaki_connect_video_profile_preset(&info.video_profile, (ChiakiVideoResolutionPreset)p->resolution, (ChiakiVideoFPSPreset)p->fps);
	if(p->bitrate)
		info.video_profile.bitrate = p->bitrate * 1000;
	info.video_profile.codec = p->hevc ? CHIAKI_CODEC_H265 : CHIAKI_CODEC_H264;
	info.video_profile_auto_downgrade = true;
	info.enable_keyboard = false;
	info.enable_dualsense = false;
	info.auto_regist = false;
	info.holepunch_session = NULL;
	info.rudp_sock = NULL;
	info.packet_loss_max = 0.05;
	info.enable_idr_on_fec_failure = true;

	chiaki_opus_decoder_init(&s->opus, &s->log);
	chiaki_opus_decoder_set_cb(&s->opus, opus_settings_cb, opus_frame_cb, s);

	ChiakiErrorCode err = chiaki_session_init(&s->session, &info, &s->log);
	if(err != CHIAKI_ERR_SUCCESS)
	{
		chiaki_opus_decoder_fini(&s->opus);
		free(s);
		if(err_out) *err_out = (int)err;
		return NULL;
	}
	s->session_inited = true;

	ChiakiAudioSink sink;
	chiaki_opus_decoder_get_sink(&s->opus, &sink);
	chiaki_session_set_audio_sink(&s->session, &sink);
	chiaki_session_set_video_sample_cb(&s->session, video_cb, s);
	chiaki_session_set_event_cb(&s->session, event_cb, s);
	if(err_out) *err_out = 0;
	return s;
}

int ck_session_start(ck_session *s)
{
	ChiakiErrorCode err = chiaki_session_start(&s->session);
	if(err == CHIAKI_ERR_SUCCESS)
		s->started = true;
	return (int)err;
}

void ck_session_stop(ck_session *s)
{
	if(s && s->started)
		chiaki_session_stop(&s->session);
}

void ck_session_destroy(ck_session *s)
{
	if(!s) return;
	if(s->started)
	{
		chiaki_session_stop(&s->session);
		chiaki_session_join(&s->session);
	}
	if(s->session_inited)
		chiaki_session_fini(&s->session);
	chiaki_opus_decoder_fini(&s->opus);
	free(s);
}

void ck_session_set_pin(ck_session *s, const char *pin)
{
	chiaki_session_set_login_pin(&s->session, (const uint8_t *)pin, strlen(pin));
}

void ck_session_request_idr(ck_session *s) { chiaki_session_request_idr(&s->session); }
void ck_session_go_home(ck_session *s) { chiaki_session_go_home(&s->session); }

void ck_session_set_controller(ck_session *s, uint32_t buttons, uint8_t l2, uint8_t r2,
                               int16_t lx, int16_t ly, int16_t rx, int16_t ry)
{
	ChiakiControllerState st;
	chiaki_controller_state_set_idle(&st);
	st.buttons = buttons;
	st.l2_state = l2;
	st.r2_state = r2;
	st.left_x = lx;
	st.left_y = ly;
	st.right_x = rx;
	st.right_y = ry;
	chiaki_session_set_controller_state(&s->session, &st);
}

// ---- Đăng ký ----
static void regist_cb(ChiakiRegistEvent *event, void *user)
{
	ck_regist *r = user;
	if(!r->cb) return;
	if(event->type == CHIAKI_REGIST_EVENT_TYPE_FINISHED_SUCCESS && event->registered_host)
	{
		ChiakiRegisteredHost *h = event->registered_host;
		char nick[0x21];
		memcpy(nick, h->server_nickname, 0x20);
		nick[0x20] = 0;
		r->cb(true, (const uint8_t *)h->rp_regist_key, h->rp_key, nick, r->user);
	}
	else
	{
		uint8_t zero[16] = {0};
		r->cb(false, zero, zero, "", r->user);
	}
}

ck_regist *ck_regist_start(const char *host, bool ps5, const uint8_t *psn_account_id, uint32_t pin,
                           ck_regist_cb cb, void *user)
{
	ck_regist *r = calloc(1, sizeof(ck_regist));
	if(!r) return NULL;
	r->cb = cb;
	r->user = user;
	strncpy(r->host, host, sizeof(r->host) - 1);
	chiaki_log_init(&r->log, CHIAKI_LOG_ALL & ~CHIAKI_LOG_VERBOSE, chiaki_log_cb_print, NULL);

	ChiakiRegistInfo info;
	memset(&info, 0, sizeof(info));
	info.target = ps5 ? CHIAKI_TARGET_PS5_1 : CHIAKI_TARGET_PS4_10;
	info.host = r->host;
	info.broadcast = false;
	info.psn_online_id = NULL;
	memcpy(info.psn_account_id, psn_account_id, CHIAKI_PSN_ACCOUNT_ID_SIZE);
	info.pin = pin;
	info.console_pin = 0;
	info.holepunch_info = NULL;

	if(chiaki_regist_start(&r->regist, &r->log, &info, regist_cb, r) != CHIAKI_ERR_SUCCESS)
	{
		free(r);
		return NULL;
	}
	r->started = true;
	return r;
}

void ck_regist_destroy(ck_regist *r)
{
	if(!r) return;
	if(r->started)
	{
		chiaki_regist_stop(&r->regist);
		chiaki_regist_fini(&r->regist);
	}
	free(r);
}
