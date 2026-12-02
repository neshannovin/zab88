// Shavix native Windows audio module. See shavix_audio.h.
//
// Everything that touches COM (SAPI) runs on the Flutter platform thread,
// which is a single-threaded apartment with a running message loop. That is
// exactly the environment SAPI was designed for, so speech output and
// recognition work the same way they do in every classic Windows program.
// No exceptions are used (the runner is built with _HAS_EXCEPTIONS=0).
#include "shavix_audio.h"

#include <windows.h>
#include <mmsystem.h>
#include <shellapi.h>
#include <sapi.h>

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <atomic>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

#include "shavix_safety.h"

#pragma comment(lib, "winmm.lib")
#pragma comment(lib, "ole32.lib")
#pragma comment(lib, "advapi32.lib")
#pragma comment(lib, "shell32.lib")

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;

namespace {

// ------------------------------------------------------------------ GUIDs
// Class ids are spelled out so we do not depend on sapi.lib.
const GUID kClsidSpVoice = {0x96749377, 0x3391, 0x11D2, {0x9E, 0xE3, 0x00, 0xC0, 0x4F, 0x79, 0x73, 0x96}};
const GUID kClsidSpObjectTokenCategory = {0xA910187F, 0x0C7A, 0x45AC, {0x92, 0xCC, 0x59, 0xED, 0xAF, 0xB7, 0x7B, 0x53}};
const GUID kClsidSpObjectToken = {0xEF411752, 0x3736, 0x4CB4, {0x9C, 0x8C, 0x8E, 0xF4, 0xCC, 0xB5, 0x8E, 0xFE}};
const GUID kClsidSpInprocRecognizer = {0x41B89B6B, 0x9399, 0x11D2, {0x96, 0x23, 0x00, 0xC0, 0x4F, 0x8E, 0xE6, 0x28}};
const GUID kClsidSpMMAudioIn = {0xCF3D2E50, 0x53F2, 0x11D2, {0x96, 0x0C, 0x00, 0xC0, 0x4F, 0x8E, 0xE6, 0x28}};

const wchar_t kCatVoices[] = L"HKEY_LOCAL_MACHINE\\SOFTWARE\\Microsoft\\Speech\\Voices";
const wchar_t kCatVoicesOneCore[] = L"HKEY_LOCAL_MACHINE\\SOFTWARE\\Microsoft\\Speech_OneCore\\Voices";
const wchar_t kCatRecognizers[] = L"HKEY_LOCAL_MACHINE\\SOFTWARE\\Microsoft\\Speech\\Recognizers";
const wchar_t kCatAudioIn[] = L"HKEY_LOCAL_MACHINE\\SOFTWARE\\Microsoft\\Speech\\AudioInput";

// ------------------------------------------------------------------ helpers
std::wstring Wide(const std::string& s) {
  if (s.empty()) return std::wstring();
  const int n = MultiByteToWideChar(CP_UTF8, 0, s.data(), static_cast<int>(s.size()), nullptr, 0);
  if (n <= 0) return std::wstring();
  std::wstring w(static_cast<size_t>(n), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, s.data(), static_cast<int>(s.size()), &w[0], n);
  return w;
}

std::string Utf8(const wchar_t* w) {
  if (w == nullptr || w[0] == 0) return std::string();
  const int n = WideCharToMultiByte(CP_UTF8, 0, w, -1, nullptr, 0, nullptr, nullptr);
  if (n <= 1) return std::string();
  std::string s(static_cast<size_t>(n - 1), '\0');
  WideCharToMultiByte(CP_UTF8, 0, w, -1, &s[0], n, nullptr, nullptr);
  return s;
}

std::string Utf8(const std::wstring& w) { return Utf8(w.c_str()); }

std::string Hex(HRESULT hr) {
  char b[24];
  snprintf(b, sizeof(b), "0x%08lX", static_cast<unsigned long>(hr));
  return std::string(b);
}

template <class T>
void Release(T*& p) {
  if (p != nullptr) {
    p->Release();
    p = nullptr;
  }
}

void Log(const std::string& s) { ShavixLog(("audio: " + s).c_str()); }

const EncodableMap* ArgsOf(const flutter::MethodCall<EncodableValue>& call) {
  return std::get_if<EncodableMap>(call.arguments());
}

std::string ArgStr(const EncodableMap* m, const char* key) {
  if (m == nullptr) return std::string();
  auto it = m->find(EncodableValue(key));
  if (it == m->end()) return std::string();
  if (const auto* s = std::get_if<std::string>(&it->second)) return *s;
  return std::string();
}

int ArgInt(const EncodableMap* m, const char* key, int def) {
  if (m == nullptr) return def;
  auto it = m->find(EncodableValue(key));
  if (it == m->end()) return def;
  if (const auto* i = std::get_if<int32_t>(&it->second)) return static_cast<int>(*i);
  if (const auto* l = std::get_if<int64_t>(&it->second)) return static_cast<int>(*l);
  if (const auto* d = std::get_if<double>(&it->second)) return static_cast<int>(*d);
  if (const auto* b = std::get_if<bool>(&it->second)) return *b ? 1 : 0;
  return def;
}

// "409" or "409;9" -> 0x409
int ParseLang(const std::wstring& s) {
  if (s.empty()) return 0;
  return static_cast<int>(wcstol(s.c_str(), nullptr, 16));
}

bool IsEnglish(int lang) { return lang != 0 && (lang & 0x3FF) == 0x09; }

// ------------------------------------------------------------------ token enumeration
struct TokenInfo {
  std::wstring id;
  std::wstring name;
  int lang = 0;
  bool onecore = false;
};

std::vector<TokenInfo> EnumTokens(const wchar_t* category, bool onecore) {
  std::vector<TokenInfo> out;
  ISpObjectTokenCategory* cat = nullptr;
  if (FAILED(CoCreateInstance(kClsidSpObjectTokenCategory, nullptr, CLSCTX_ALL, __uuidof(ISpObjectTokenCategory),
                              reinterpret_cast<void**>(&cat))) ||
      cat == nullptr) {
    return out;
  }
  if (SUCCEEDED(cat->SetId(category, FALSE))) {
    IEnumSpObjectTokens* en = nullptr;
    if (SUCCEEDED(cat->EnumTokens(nullptr, nullptr, &en)) && en != nullptr) {
      for (;;) {
        ISpObjectToken* tok = nullptr;
        ULONG got = 0;
        if (en->Next(1, &tok, &got) != S_OK || tok == nullptr) break;
        TokenInfo info;
        info.onecore = onecore;
        WCHAR* id = nullptr;
        if (SUCCEEDED(tok->GetId(&id)) && id != nullptr) {
          info.id = id;
          CoTaskMemFree(id);
        }
        WCHAR* name = nullptr;
        if (SUCCEEDED(tok->GetStringValue(nullptr, &name)) && name != nullptr) {
          info.name = name;
          CoTaskMemFree(name);
        }
        ISpDataKey* attrs = nullptr;
        if (SUCCEEDED(tok->OpenKey(L"Attributes", &attrs)) && attrs != nullptr) {
          WCHAR* lang = nullptr;
          if (SUCCEEDED(attrs->GetStringValue(L"Language", &lang)) && lang != nullptr) {
            info.lang = ParseLang(lang);
            CoTaskMemFree(lang);
          }
          if (info.name.empty()) {
            WCHAR* nm = nullptr;
            if (SUCCEEDED(attrs->GetStringValue(L"Name", &nm)) && nm != nullptr) {
              info.name = nm;
              CoTaskMemFree(nm);
            }
          }
          attrs->Release();
        }
        if (!info.id.empty()) out.push_back(info);
        tok->Release();
      }
      en->Release();
    }
  }
  cat->Release();
  return out;
}

ISpObjectToken* TokenFromId(const std::wstring& id) {
  ISpObjectToken* tok = nullptr;
  if (FAILED(CoCreateInstance(kClsidSpObjectToken, nullptr, CLSCTX_ALL, __uuidof(ISpObjectToken),
                              reinterpret_cast<void**>(&tok))) ||
      tok == nullptr) {
    return nullptr;
  }
  if (FAILED(tok->SetId(nullptr, id.c_str(), FALSE))) {
    tok->Release();
    return nullptr;
  }
  return tok;
}

// Orders candidates: exact language, then any English; classic SAPI before OneCore.
std::vector<TokenInfo> RankEnglish(const std::vector<TokenInfo>& all, int want) {
  std::vector<TokenInfo> out;
  for (int pass = 0; pass < 4; pass++) {
    for (const auto& t : all) {
      const bool exact = t.lang == want;
      const bool eng = IsEnglish(t.lang);
      const bool ok = (pass == 0 && exact && !t.onecore) || (pass == 1 && exact && t.onecore) ||
                      (pass == 2 && eng && !exact && !t.onecore) || (pass == 3 && eng && !exact && t.onecore);
      if (ok) out.push_back(t);
    }
  }
  return out;
}

// ================================================================== TTS
ISpVoice* g_voice = nullptr;
std::wstring g_voiceId;  // token currently selected
std::string g_voiceName;
std::vector<TokenInfo> g_voices;
bool g_voicesLoaded = false;

void LoadVoices() {
  if (g_voicesLoaded) return;
  g_voicesLoaded = true;
  g_voices = EnumTokens(kCatVoices, false);
  std::vector<TokenInfo> oc = EnumTokens(kCatVoicesOneCore, true);
  for (const auto& v : oc) {
    bool dup = false;
    for (const auto& e : g_voices) {
      if (e.name == v.name) dup = true;
    }
    if (!dup) g_voices.push_back(v);
  }
  Log("voices found: " + std::to_string(g_voices.size()));
}

HRESULT EnsureVoice() {
  if (g_voice != nullptr) return S_OK;
  HRESULT hr = CoCreateInstance(kClsidSpVoice, nullptr, CLSCTX_ALL, __uuidof(ISpVoice), reinterpret_cast<void**>(&g_voice));
  if (FAILED(hr)) {
    g_voice = nullptr;
    Log("CoCreateInstance(SpVoice) failed " + Hex(hr));
    return hr;
  }
  g_voice->SetVolume(100);
  return S_OK;
}

bool TrySetVoice(const TokenInfo& t) {
  if (g_voiceId == t.id) return true;
  ISpObjectToken* tok = TokenFromId(t.id);
  if (tok == nullptr) return false;
  const HRESULT hr = g_voice->SetVoice(tok);
  tok->Release();
  if (FAILED(hr)) {
    Log("SetVoice failed " + Hex(hr) + " for " + Utf8(t.name));
    return false;
  }
  g_voiceId = t.id;
  g_voiceName = Utf8(t.name);
  return true;
}

// Selects a voice: explicit id first, otherwise the best English voice.
void SelectVoice(const std::wstring& preferred, int lang, std::vector<TokenInfo>* rest) {
  LoadVoices();
  rest->clear();
  if (!preferred.empty()) {
    for (const auto& v : g_voices) {
      if (v.id == preferred && TrySetVoice(v)) {
        for (const auto& o : RankEnglish(g_voices, lang)) {
          if (o.id != v.id) rest->push_back(o);
        }
        return;
      }
    }
  }
  std::vector<TokenInfo> ranked = RankEnglish(g_voices, lang);
  for (size_t i = 0; i < ranked.size(); i++) {
    if (TrySetVoice(ranked[i])) {
      for (size_t j = i + 1; j < ranked.size(); j++) rest->push_back(ranked[j]);
      return;
    }
  }
}

EncodableMap TtsSpeak(const EncodableMap* a) {
  EncodableMap r;
  HRESULT hr = EnsureVoice();
  if (FAILED(hr)) {
    r[EncodableValue("ok")] = EncodableValue(false);
    r[EncodableValue("error")] = EncodableValue("SpVoice unavailable " + Hex(hr));
    return r;
  }
  const std::wstring text = Wide(ArgStr(a, "text"));
  const int rate = ArgInt(a, "rate", 0);
  const int lang = ArgInt(a, "lang", 0x409);
  const std::wstring pref = Wide(ArgStr(a, "voice"));
  std::vector<TokenInfo> rest;
  SelectVoice(pref, lang, &rest);
  g_voice->SetRate(rate < -10 ? -10 : (rate > 10 ? 10 : rate));
  g_voice->SetVolume(100);
  const DWORD flags = SPF_ASYNC | SPF_PURGEBEFORESPEAK | SPF_IS_NOT_XML;
  hr = g_voice->Speak(text.c_str(), flags, nullptr);
  // A voice whose engine cannot start fails here: try the next English voice.
  for (size_t i = 0; FAILED(hr) && i < rest.size(); i++) {
    if (TrySetVoice(rest[i])) hr = g_voice->Speak(text.c_str(), flags, nullptr);
  }
  r[EncodableValue("ok")] = EncodableValue(SUCCEEDED(hr));
  r[EncodableValue("hr")] = EncodableValue(Hex(hr));
  r[EncodableValue("voice")] = EncodableValue(g_voiceName.empty() ? std::string("default") : g_voiceName);
  if (FAILED(hr)) r[EncodableValue("error")] = EncodableValue("Speak failed " + Hex(hr));
  return r;
}

EncodableMap TtsBusy() {
  EncodableMap r;
  bool busy = false;
  std::string last = "0x00000000";
  if (g_voice != nullptr) {
    busy = g_voice->WaitUntilDone(0) == S_FALSE;
    SPVOICESTATUS st;
    memset(&st, 0, sizeof(st));
    if (SUCCEEDED(g_voice->GetStatus(&st, nullptr))) last = Hex(st.hrLastResult);
  }
  r[EncodableValue("busy")] = EncodableValue(busy);
  r[EncodableValue("last")] = EncodableValue(last);
  return r;
}

void TtsStop() {
  if (g_voice != nullptr) g_voice->Speak(nullptr, SPF_ASYNC | SPF_PURGEBEFORESPEAK, nullptr);
}

EncodableList TtsVoices() {
  LoadVoices();
  EncodableList l;
  for (const auto& v : g_voices) {
    EncodableMap m;
    m[EncodableValue("id")] = EncodableValue(Utf8(v.id));
    m[EncodableValue("name")] = EncodableValue(Utf8(v.name));
    m[EncodableValue("lang")] = EncodableValue(v.lang);
    m[EncodableValue("english")] = EncodableValue(IsEnglish(v.lang));
    m[EncodableValue("onecore")] = EncodableValue(v.onecore);
    l.push_back(EncodableValue(m));
  }
  return l;
}

// ================================================================== speech recognition
ISpRecognizer* g_rec = nullptr;
ISpRecoContext* g_ctx = nullptr;
ISpRecoGrammar* g_gram = nullptr;
std::string g_recName;

void SttRelease() {
  if (g_rec != nullptr) g_rec->SetRecoState(SPRST_INACTIVE);
  if (g_gram != nullptr) g_gram->SetDictationState(SPRS_INACTIVE);
  Release(g_gram);
  Release(g_ctx);
  Release(g_rec);
}

void FreeEvent(SPEVENT* e) {
  if (e->lParam == 0) return;
  if (e->elParamType == SPET_LPARAM_IS_OBJECT || e->elParamType == SPET_LPARAM_IS_TOKEN) {
    reinterpret_cast<IUnknown*>(e->lParam)->Release();
  } else if (e->elParamType == SPET_LPARAM_IS_POINTER || e->elParamType == SPET_LPARAM_IS_STRING) {
    CoTaskMemFree(reinterpret_cast<void*>(e->lParam));
  }
  e->lParam = 0;
}

EncodableMap SttInfo(int lang) {
  EncodableMap r;
  std::vector<TokenInfo> all = EnumTokens(kCatRecognizers, false);
  std::vector<TokenInfo> eng = RankEnglish(all, lang);
  EncodableList list;
  for (const auto& t : all) {
    EncodableMap m;
    m[EncodableValue("name")] = EncodableValue(Utf8(t.name));
    m[EncodableValue("lang")] = EncodableValue(t.lang);
    list.push_back(EncodableValue(m));
  }
  r[EncodableValue("available")] = EncodableValue(!eng.empty());
  r[EncodableValue("name")] = EncodableValue(eng.empty() ? std::string() : Utf8(eng[0].name));
  r[EncodableValue("all")] = EncodableValue(list);
  r[EncodableValue("mics")] = EncodableValue(static_cast<int>(waveInGetNumDevs()));
  return r;
}

HRESULT SetDefaultInput() {
  // 1. default audio-input token (what Control Panel > Speech uses)
  ISpObjectTokenCategory* cat = nullptr;
  HRESULT hr = CoCreateInstance(kClsidSpObjectTokenCategory, nullptr, CLSCTX_ALL, __uuidof(ISpObjectTokenCategory),
                                reinterpret_cast<void**>(&cat));
  if (SUCCEEDED(hr) && cat != nullptr) {
    if (SUCCEEDED(cat->SetId(kCatAudioIn, FALSE))) {
      WCHAR* id = nullptr;
      if (SUCCEEDED(cat->GetDefaultTokenId(&id)) && id != nullptr) {
        ISpObjectToken* tok = TokenFromId(id);
        CoTaskMemFree(id);
        if (tok != nullptr) {
          hr = g_rec->SetInput(tok, TRUE);
          tok->Release();
          if (SUCCEEDED(hr)) {
            cat->Release();
            return hr;
          }
        }
      }
    }
    cat->Release();
  }
  // 2. multimedia audio-in object on the default (mapped) device
  IUnknown* audio = nullptr;
  hr = CoCreateInstance(kClsidSpMMAudioIn, nullptr, CLSCTX_ALL, __uuidof(IUnknown), reinterpret_cast<void**>(&audio));
  if (FAILED(hr) || audio == nullptr) return FAILED(hr) ? hr : E_FAIL;
  hr = g_rec->SetInput(audio, TRUE);
  audio->Release();
  return hr;
}

EncodableMap SttStart(const EncodableMap* a) {
  EncodableMap r;
  SttRelease();
  const int lang = ArgInt(a, "lang", 0x409);
  std::vector<TokenInfo> eng = RankEnglish(EnumTokens(kCatRecognizers, false), lang);
  auto fail = [&r](const std::string& code, HRESULT hr) {
    SttRelease();
    r[EncodableValue("ok")] = EncodableValue(false);
    r[EncodableValue("error")] = EncodableValue(code + (hr != S_OK ? " " + Hex(hr) : std::string()));
    Log("stt start failed: " + code + " " + Hex(hr));
    return r;
  };
  if (eng.empty()) return fail("no-english-recognizer", S_OK);
  if (waveInGetNumDevs() == 0) return fail("no-microphone", S_OK);
  HRESULT hr = CoCreateInstance(kClsidSpInprocRecognizer, nullptr, CLSCTX_ALL, __uuidof(ISpRecognizer),
                                reinterpret_cast<void**>(&g_rec));
  if (FAILED(hr) || g_rec == nullptr) {
    g_rec = nullptr;
    return fail("recognizer-create", hr);
  }
  bool engineSet = false;
  for (const auto& t : eng) {
    ISpObjectToken* tok = TokenFromId(t.id);
    if (tok == nullptr) continue;
    hr = g_rec->SetRecognizer(tok);
    tok->Release();
    if (SUCCEEDED(hr)) {
      g_recName = Utf8(t.name);
      engineSet = true;
      break;
    }
  }
  if (!engineSet) return fail("recognizer-engine", hr);
  hr = SetDefaultInput();
  if (FAILED(hr)) return fail("microphone-input", hr);
  hr = g_rec->CreateRecoContext(&g_ctx);
  if (FAILED(hr) || g_ctx == nullptr) {
    g_ctx = nullptr;
    return fail("context", hr);
  }
  ULONGLONG interest = SPFEI(SPEI_RECOGNITION) | SPFEI(SPEI_HYPOTHESIS) | SPFEI(SPEI_FALSE_RECOGNITION) |
                       SPFEI(SPEI_SOUND_START) | SPFEI(SPEI_SOUND_END) | SPFEI(SPEI_END_SR_STREAM) |
                       SPFEI(SPEI_SR_AUDIO_LEVEL);
  hr = g_ctx->SetInterest(interest, interest);
  if (FAILED(hr)) {
    interest = SPFEI(SPEI_RECOGNITION) | SPFEI(SPEI_HYPOTHESIS) | SPFEI(SPEI_FALSE_RECOGNITION) |
               SPFEI(SPEI_SOUND_START) | SPFEI(SPEI_SOUND_END);
    hr = g_ctx->SetInterest(interest, interest);
    if (FAILED(hr)) return fail("interest", hr);
  }
  hr = g_ctx->CreateGrammar(1, &g_gram);
  if (FAILED(hr) || g_gram == nullptr) {
    g_gram = nullptr;
    return fail("grammar", hr);
  }
  hr = g_gram->LoadDictation(nullptr, SPLO_STATIC);
  if (FAILED(hr)) return fail("dictation-load", hr);
  hr = g_gram->SetDictationState(SPRS_ACTIVE);
  if (FAILED(hr)) return fail("dictation-state", hr);
  hr = g_rec->SetRecoState(SPRST_ACTIVE);
  if (FAILED(hr)) return fail("reco-state", hr);
  r[EncodableValue("ok")] = EncodableValue(true);
  r[EncodableValue("engine")] = EncodableValue(g_recName);
  Log("stt started with " + g_recName);
  return r;
}

std::string PhraseText(LPARAM lp) {
  std::string out;
  if (lp == 0) return out;
  IUnknown* u = reinterpret_cast<IUnknown*>(lp);
  ISpRecoResult* res = nullptr;
  if (SUCCEEDED(u->QueryInterface(__uuidof(ISpRecoResult), reinterpret_cast<void**>(&res))) && res != nullptr) {
    WCHAR* text = nullptr;
    if (SUCCEEDED(res->GetText(SP_GETWHOLEPHRASE, SP_GETWHOLEPHRASE, TRUE, &text, nullptr)) && text != nullptr) {
      out = Utf8(text);
      CoTaskMemFree(text);
    }
    res->Release();
  }
  return out;
}

EncodableMap SttPoll() {
  EncodableMap r;
  EncodableList events;
  if (g_ctx != nullptr) {
    for (int guard = 0; guard < 200; guard++) {
      SPEVENT ev;
      memset(&ev, 0, sizeof(ev));
      ULONG fetched = 0;
      if (FAILED(g_ctx->GetEvents(1, &ev, &fetched)) || fetched == 0) break;
      EncodableMap m;
      const int id = static_cast<int>(ev.eEventId);
      if (id == SPEI_HYPOTHESIS || id == SPEI_RECOGNITION) {
        m[EncodableValue("t")] = EncodableValue(id == SPEI_RECOGNITION ? "rec" : "hyp");
        m[EncodableValue("text")] = EncodableValue(PhraseText(ev.lParam));
      } else if (id == SPEI_FALSE_RECOGNITION) {
        m[EncodableValue("t")] = EncodableValue("false");
      } else if (id == SPEI_SOUND_START) {
        m[EncodableValue("t")] = EncodableValue("sound");
      } else if (id == SPEI_SOUND_END) {
        m[EncodableValue("t")] = EncodableValue("silence");
      } else if (id == SPEI_END_SR_STREAM) {
        m[EncodableValue("t")] = EncodableValue("end");
      } else if (id == SPEI_SR_AUDIO_LEVEL) {
        m[EncodableValue("t")] = EncodableValue("level");
        m[EncodableValue("v")] = EncodableValue(static_cast<int>(ev.wParam));
      }
      FreeEvent(&ev);
      if (!m.empty()) events.push_back(EncodableValue(m));
    }
  }
  r[EncodableValue("active")] = EncodableValue(g_ctx != nullptr);
  r[EncodableValue("events")] = EncodableValue(events);
  return r;
}

// ================================================================== recorder (waveIn)
struct Recorder {
  std::thread th;
  std::atomic<bool> stop{false};
  std::atomic<int> state{0};  // 0 idle, 1 starting, 2 recording, 3 finished, -1 failed
  std::atomic<int> level{0};
  std::atomic<long long> dataBytes{0};
  std::mutex mu;
  std::string error;
  std::wstring path;
  int rate = 16000;
  bool mulaw = true;
};

// Never destroyed: a joinable std::thread must not be destructed at exit.
Recorder* g_recorder = new Recorder();

uint8_t MuLaw(int16_t sample) {
  const int kBias = 0x84;
  const int kClip = 32635;
  int s = sample;
  const int sign = s < 0 ? 0x80 : 0;
  if (s < 0) s = -s;
  if (s > kClip) s = kClip;
  s += kBias;
  int exponent = 7;
  for (int mask = 0x4000; (s & mask) == 0 && exponent > 0; exponent--, mask >>= 1) {
  }
  const int mantissa = (s >> (exponent + 3)) & 0x0F;
  return static_cast<uint8_t>(~(sign | (exponent << 4) | mantissa));
}

void Put16(std::vector<uint8_t>* b, uint32_t v) {
  b->push_back(static_cast<uint8_t>(v & 0xFF));
  b->push_back(static_cast<uint8_t>((v >> 8) & 0xFF));
}
void Put32(std::vector<uint8_t>* b, uint32_t v) {
  Put16(b, v & 0xFFFF);
  Put16(b, (v >> 16) & 0xFFFF);
}
void PutTag(std::vector<uint8_t>* b, const char* t) {
  for (int i = 0; i < 4; i++) b->push_back(static_cast<uint8_t>(t[i]));
}

std::vector<uint8_t> WavHeader(int rate, bool mulaw, uint32_t data) {
  std::vector<uint8_t> h;
  PutTag(&h, "RIFF");
  Put32(&h, mulaw ? 50 + data : 36 + data);
  PutTag(&h, "WAVE");
  PutTag(&h, "fmt ");
  Put32(&h, mulaw ? 18 : 16);
  Put16(&h, mulaw ? 7 : 1);  // WAVE_FORMAT_MULAW / PCM
  Put16(&h, 1);
  Put32(&h, static_cast<uint32_t>(rate));
  Put32(&h, static_cast<uint32_t>(mulaw ? rate : rate * 2));
  Put16(&h, mulaw ? 1 : 2);
  Put16(&h, mulaw ? 8 : 16);
  if (mulaw) {
    Put16(&h, 0);
    PutTag(&h, "fact");
    Put32(&h, 4);
    Put32(&h, data);
  }
  PutTag(&h, "data");
  Put32(&h, data);
  return h;
}

void RecorderThread() {
  Recorder* R = g_recorder;
  const int rate = R->rate;
  const bool mulaw = R->mulaw;
  auto failWith = [R](const std::string& e) {
    {
      std::lock_guard<std::mutex> lock(R->mu);
      R->error = e;
    }
    Log("recorder: " + e);
    R->state = -1;
  };
  WAVEFORMATEX fmt;
  memset(&fmt, 0, sizeof(fmt));
  fmt.wFormatTag = WAVE_FORMAT_PCM;
  fmt.nChannels = 1;
  fmt.nSamplesPerSec = static_cast<DWORD>(rate);
  fmt.wBitsPerSample = 16;
  fmt.nBlockAlign = 2;
  fmt.nAvgBytesPerSec = static_cast<DWORD>(rate * 2);
  HANDLE ev = CreateEventW(nullptr, FALSE, FALSE, nullptr);
  if (ev == nullptr) {
    failWith("CreateEvent failed");
    return;
  }
  HWAVEIN h = nullptr;
  MMRESULT mr = waveInOpen(&h, WAVE_MAPPER, &fmt, reinterpret_cast<DWORD_PTR>(ev), 0, CALLBACK_EVENT);
  if (mr != MMSYSERR_NOERROR) {
    CloseHandle(ev);
    failWith(mr == MMSYSERR_BADDEVICEID || mr == MMSYSERR_NODRIVER ? "no-microphone" : "waveInOpen error " + std::to_string(mr));
    return;
  }
  FILE* fp = nullptr;
  if (_wfopen_s(&fp, R->path.c_str(), L"wb") != 0 || fp == nullptr) {
    waveInClose(h);
    CloseHandle(ev);
    failWith("cannot create file");
    return;
  }
  std::vector<uint8_t> head = WavHeader(rate, mulaw, 0);
  fwrite(head.data(), 1, head.size(), fp);

  const int kBufs = 8;
  const DWORD bytes = static_cast<DWORD>(rate / 10 * 2);  // 100 ms per buffer
  std::vector<std::vector<char>> data(kBufs, std::vector<char>(bytes));
  std::vector<WAVEHDR> hdr(kBufs);
  for (int i = 0; i < kBufs; i++) {
    memset(&hdr[i], 0, sizeof(WAVEHDR));
    hdr[i].lpData = data[i].data();
    hdr[i].dwBufferLength = bytes;
    waveInPrepareHeader(h, &hdr[i], sizeof(WAVEHDR));
    waveInAddBuffer(h, &hdr[i], sizeof(WAVEHDR));
  }
  mr = waveInStart(h);
  if (mr != MMSYSERR_NOERROR) {
    waveInReset(h);
    for (int i = 0; i < kBufs; i++) waveInUnprepareHeader(h, &hdr[i], sizeof(WAVEHDR));
    waveInClose(h);
    CloseHandle(ev);
    fclose(fp);
    failWith("waveInStart error " + std::to_string(mr));
    return;
  }
  R->state = 2;
  std::vector<uint8_t> enc;
  uint32_t written = 0;
  int next = 0;
  auto drain = [&](bool requeue) {
    for (int guard = 0; guard < kBufs; guard++) {
      WAVEHDR& w = hdr[next];
      if ((w.dwFlags & WHDR_DONE) == 0) break;
      const DWORD n = w.dwBytesRecorded;
      const int16_t* s = reinterpret_cast<const int16_t*>(w.lpData);
      const DWORD count = n / 2;
      int peak = 0;
      if (mulaw) enc.resize(count);
      for (DWORD k = 0; k < count; k++) {
        int v = s[k];
        if (v < 0) v = -v;
        if (v > peak) peak = v;
        if (mulaw) enc[k] = MuLaw(s[k]);
      }
      if (count > 0) {
        R->level = peak * 100 / 32768;
        if (mulaw) {
          fwrite(enc.data(), 1, count, fp);
          written += count;
        } else {
          fwrite(w.lpData, 1, count * 2, fp);
          written += count * 2;
        }
        R->dataBytes = written;
      }
      w.dwFlags &= ~static_cast<DWORD>(WHDR_DONE);
      if (requeue) waveInAddBuffer(h, &w, sizeof(WAVEHDR));
      next = (next + 1) % kBufs;
    }
  };
  while (!R->stop) {
    WaitForSingleObject(ev, 100);
    drain(true);
  }
  waveInStop(h);
  waveInReset(h);
  drain(false);
  for (int i = 0; i < kBufs; i++) waveInUnprepareHeader(h, &hdr[i], sizeof(WAVEHDR));
  waveInClose(h);
  CloseHandle(ev);
  head = WavHeader(rate, mulaw, written);
  fseek(fp, 0, SEEK_SET);
  fwrite(head.data(), 1, head.size(), fp);
  fclose(fp);
  R->level = 0;
  R->state = 3;
}

EncodableMap RecStart(const EncodableMap* a) {
  EncodableMap r;
  Recorder* R = g_recorder;
  if (R->state == 1 || R->state == 2) {
    r[EncodableValue("ok")] = EncodableValue(false);
    r[EncodableValue("error")] = EncodableValue("busy");
    return r;
  }
  if (R->th.joinable()) R->th.join();
  R->path = Wide(ArgStr(a, "path"));
  R->rate = ArgInt(a, "rate", 16000);
  R->mulaw = ArgStr(a, "format") != "pcm";
  R->stop = false;
  R->dataBytes = 0;
  R->level = 0;
  {
    std::lock_guard<std::mutex> lock(R->mu);
    R->error.clear();
  }
  R->state = 1;
  R->th = std::thread(RecorderThread);
  for (int i = 0; i < 300 && R->state == 1; i++) Sleep(10);
  const bool ok = R->state == 2;
  if (!ok && R->state == 1) {
    // still starting after 3 s: give up
    R->stop = true;
  }
  if (!ok && R->th.joinable() && R->state != 1) R->th.join();
  r[EncodableValue("ok")] = EncodableValue(ok);
  if (!ok) {
    std::lock_guard<std::mutex> lock(R->mu);
    r[EncodableValue("error")] = EncodableValue(R->error.empty() ? std::string("timeout") : R->error);
  }
  return r;
}

EncodableMap RecStop() {
  EncodableMap r;
  Recorder* R = g_recorder;
  R->stop = true;
  if (R->th.joinable()) R->th.join();
  r[EncodableValue("ok")] = EncodableValue(R->state == 3);
  r[EncodableValue("path")] = EncodableValue(Utf8(R->path));
  r[EncodableValue("bytes")] = EncodableValue(static_cast<int64_t>(R->dataBytes.load()));
  R->state = 0;
  return r;
}

EncodableMap RecLevel() {
  EncodableMap r;
  r[EncodableValue("level")] = EncodableValue(g_recorder->level.load());
  r[EncodableValue("recording")] = EncodableValue(g_recorder->state == 2);
  r[EncodableValue("bytes")] = EncodableValue(static_cast<int64_t>(g_recorder->dataBytes.load()));
  return r;
}

// ================================================================== playback (MCI)
bool g_playOpen = false;

std::string MciError(MCIERROR e) {
  wchar_t b[256] = L"";
  mciGetErrorStringW(e, b, 256);
  return Utf8(b);
}

void PlayClose() {
  if (g_playOpen) {
    mciSendStringW(L"stop shxplay", nullptr, 0, nullptr);
    mciSendStringW(L"close shxplay", nullptr, 0, nullptr);
    g_playOpen = false;
  }
  PlaySoundW(nullptr, nullptr, 0);
}

EncodableMap PlayStart(const EncodableMap* a) {
  EncodableMap r;
  PlayClose();
  const std::wstring p = Wide(ArgStr(a, "path"));
  const wchar_t* types[] = {L" type mpegvideo", L"", L" type waveaudio"};
  MCIERROR e = 0;
  for (const wchar_t* t : types) {
    std::wstring cmd = L"open \"" + p + L"\"" + t + L" alias shxplay";
    e = mciSendStringW(cmd.c_str(), nullptr, 0, nullptr);
    if (e == 0) break;
  }
  if (e == 0) {
    g_playOpen = true;
    e = mciSendStringW(L"play shxplay", nullptr, 0, nullptr);
    if (e == 0) {
      r[EncodableValue("ok")] = EncodableValue(true);
      r[EncodableValue("engine")] = EncodableValue("mci");
      return r;
    }
    PlayClose();
  }
  // last resort for WAV files: PlaySound (no progress information)
  if (PlaySoundW(p.c_str(), nullptr, SND_FILENAME | SND_ASYNC | SND_NODEFAULT)) {
    r[EncodableValue("ok")] = EncodableValue(true);
    r[EncodableValue("engine")] = EncodableValue("playsound");
    return r;
  }
  r[EncodableValue("ok")] = EncodableValue(false);
  r[EncodableValue("error")] = EncodableValue(MciError(e));
  return r;
}

bool PlayBusy() {
  if (!g_playOpen) return false;
  wchar_t mode[64] = L"";
  if (mciSendStringW(L"status shxplay mode", mode, 64, nullptr) != 0) return false;
  return wcscmp(mode, L"playing") == 0 || wcscmp(mode, L"seeking") == 0;
}

// Short test tone (speaker check that does not depend on any speech engine).
std::vector<uint8_t>* g_tone = nullptr;

bool PlayTone() {
  if (g_tone == nullptr) {
    const int rate = 44100;
    const int n = rate * 7 / 10;
    g_tone = new std::vector<uint8_t>(WavHeader(rate, false, static_cast<uint32_t>(n * 2)));
    for (int i = 0; i < n; i++) {
      double env = 1.0;
      const int fade = rate / 50;
      if (i < fade) env = static_cast<double>(i) / fade;
      if (n - i < fade) env = static_cast<double>(n - i) / fade;
      const double f = i < n / 2 ? 660.0 : 880.0;
      const int v = static_cast<int>(sin(2.0 * 3.14159265358979 * f * i / rate) * 12000.0 * env);
      g_tone->push_back(static_cast<uint8_t>(v & 0xFF));
      g_tone->push_back(static_cast<uint8_t>((v >> 8) & 0xFF));
    }
  }
  return PlaySoundW(reinterpret_cast<LPCWSTR>(g_tone->data()), nullptr, SND_MEMORY | SND_ASYNC | SND_NODEFAULT) != FALSE;
}

// ================================================================== system helpers
std::string RegValue(HKEY root, const wchar_t* path) {
  wchar_t buf[64] = L"";
  DWORD size = sizeof(buf);
  if (RegGetValueW(root, path, L"Value", RRF_RT_REG_SZ, nullptr, buf, &size) != ERROR_SUCCESS) return std::string();
  return Utf8(buf);
}

EncodableMap MicPrivacy() {
  const wchar_t* base = L"Software\\Microsoft\\Windows\\CurrentVersion\\CapabilityAccessManager\\ConsentStore\\microphone";
  const wchar_t* np = L"Software\\Microsoft\\Windows\\CurrentVersion\\CapabilityAccessManager\\ConsentStore\\microphone\\NonPackaged";
  EncodableMap r;
  r[EncodableValue("user")] = EncodableValue(RegValue(HKEY_CURRENT_USER, base));
  r[EncodableValue("desktop")] = EncodableValue(RegValue(HKEY_CURRENT_USER, np));
  r[EncodableValue("machine")] = EncodableValue(RegValue(HKEY_LOCAL_MACHINE, base));
  return r;
}

EncodableMap Devices() {
  EncodableMap r;
  EncodableList ins, outs;
  const UINT ni = waveInGetNumDevs();
  for (UINT i = 0; i < ni; i++) {
    WAVEINCAPSW c;
    memset(&c, 0, sizeof(c));
    if (waveInGetDevCapsW(i, &c, sizeof(c)) == MMSYSERR_NOERROR) ins.push_back(EncodableValue(Utf8(c.szPname)));
  }
  const UINT no = waveOutGetNumDevs();
  for (UINT i = 0; i < no; i++) {
    WAVEOUTCAPSW c;
    memset(&c, 0, sizeof(c));
    if (waveOutGetDevCapsW(i, &c, sizeof(c)) == MMSYSERR_NOERROR) outs.push_back(EncodableValue(Utf8(c.szPname)));
  }
  r[EncodableValue("inputs")] = EncodableValue(ins);
  r[EncodableValue("outputs")] = EncodableValue(outs);
  return r;
}

// ================================================================== channel
flutter::MethodChannel<EncodableValue>* g_channel = nullptr;

void Handle(const flutter::MethodCall<EncodableValue>& call, std::unique_ptr<flutter::MethodResult<EncodableValue>> result) {
  const std::string& m = call.method_name();
  const EncodableMap* a = ArgsOf(call);
  if (m == "ping") {
    result->Success(EncodableValue("pong"));
  } else if (m == "ttsSpeak") {
    result->Success(EncodableValue(TtsSpeak(a)));
  } else if (m == "ttsBusy") {
    result->Success(EncodableValue(TtsBusy()));
  } else if (m == "ttsStop") {
    TtsStop();
    result->Success(EncodableValue(true));
  } else if (m == "ttsVoices") {
    result->Success(EncodableValue(TtsVoices()));
  } else if (m == "sttInfo") {
    result->Success(EncodableValue(SttInfo(ArgInt(a, "lang", 0x409))));
  } else if (m == "sttStart") {
    result->Success(EncodableValue(SttStart(a)));
  } else if (m == "sttPoll") {
    result->Success(EncodableValue(SttPoll()));
  } else if (m == "sttStop") {
    SttRelease();
    result->Success(EncodableValue(true));
  } else if (m == "recStart") {
    result->Success(EncodableValue(RecStart(a)));
  } else if (m == "recStop") {
    result->Success(EncodableValue(RecStop()));
  } else if (m == "recLevel") {
    result->Success(EncodableValue(RecLevel()));
  } else if (m == "playStart") {
    result->Success(EncodableValue(PlayStart(a)));
  } else if (m == "playBusy") {
    result->Success(EncodableValue(PlayBusy()));
  } else if (m == "playStop") {
    PlayClose();
    result->Success(EncodableValue(true));
  } else if (m == "tone") {
    result->Success(EncodableValue(PlayTone()));
  } else if (m == "micPrivacy") {
    result->Success(EncodableValue(MicPrivacy()));
  } else if (m == "devices") {
    result->Success(EncodableValue(Devices()));
  } else if (m == "openUri") {
    const std::wstring uri = Wide(ArgStr(a, "uri"));
    const HINSTANCE hi = ShellExecuteW(nullptr, L"open", uri.c_str(), nullptr, nullptr, SW_SHOWNORMAL);
    result->Success(EncodableValue(reinterpret_cast<INT_PTR>(hi) > 32));
  } else {
    result->NotImplemented();
  }
}

}  // namespace

void ShavixRegisterAudioChannel(flutter::BinaryMessenger* messenger) {
  if (messenger == nullptr) return;
  // Intentionally never deleted (lives as long as the process).
  g_channel = new flutter::MethodChannel<EncodableValue>(messenger, "shavix/win_audio",
                                                         &flutter::StandardMethodCodec::GetInstance());
  g_channel->SetMethodCallHandler(
      [](const flutter::MethodCall<EncodableValue>& call, std::unique_ptr<flutter::MethodResult<EncodableValue>> result) {
        Handle(call, std::move(result));
      });
  ShavixLog("audio channel registered");
}
