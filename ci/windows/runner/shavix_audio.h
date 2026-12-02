// Shavix native Windows audio module (see shavix_audio.cpp).
//  * text-to-speech through SAPI 5 on the platform thread (STA + message loop)
//    using every English voice the PC has (classic SAPI and OneCore voices)
//  * offline speech recognition through the SAPI in-process recognizer
//  * microphone recorder (waveIn -> WAV), microphone level, device list
//  * audio file playback through MCI (no Media Foundation plugin needed)
//  * microphone privacy check and "open Windows settings" helper
// Exposed to Dart on the method channel "shavix/win_audio".
#ifndef SHAVIX_AUDIO_H_
#define SHAVIX_AUDIO_H_

#include <flutter/binary_messenger.h>

void ShavixRegisterAudioChannel(flutter::BinaryMessenger* messenger);

#endif  // SHAVIX_AUDIO_H_
