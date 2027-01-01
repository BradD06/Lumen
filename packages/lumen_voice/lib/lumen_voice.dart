/// Озвучка: сервер голоса, деление текста на фразы, кеш, очередь подгрузки и время слов.
library;

export 'src/book_cast.dart';
export 'src/book_moods.dart';
export 'src/book_order.dart';
export 'src/catalog.dart';
export 'src/chapter_title.dart';

export 'package:lumen_core/lumen_core.dart' show detectLanguage;

export 'src/language.dart' show VoiceLanguages;
export 'src/narration.dart';
export 'src/phrase_cache.dart';
export 'src/phrase_queue.dart';
export 'src/sentences.dart' show Span, sentenceSpans;
export 'src/server_link.dart';
export 'src/server_settings.dart';
export 'src/server_state.dart';
export 'src/speech_alignment.dart';
export 'src/speech_text.dart';
export 'src/speech_timing.dart';
export 'src/voice_design.dart';
export 'src/voice_error.dart';
export 'src/voice_reserve.dart';
export 'src/voice_server.dart';
