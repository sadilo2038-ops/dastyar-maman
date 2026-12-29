import 'package:flutter/material.dart';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:llama_flutter_android/llama_flutter_android.dart';
import 'package:path_provider/path_provider.dart';

void main() {
  runApp(const DastyarMamanApp());
}

class DastyarMamanApp extends StatelessWidget {
  const DastyarMamanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'همیشه کنار مامان',
      theme: ThemeData(
        colorSchemeSeed: Colors.pink,
        useMaterial3: true,
      ),
      home: const ChatPage(),
    );
  }
}

class ChatPage extends StatefulWidget {
  const ChatPage({super.key});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final controller = TextEditingController();
  final scrollController = ScrollController();
  final FlutterTts speech = FlutterTts();
  final LlamaController llama = LlamaController();
  final List<String> messages = [];
  final List<ChatMessage> conversation = [];
  bool exitPending = false;
  bool isModelReady = false;
  bool isModelBusy = false;
  bool isGenerating = false;
  double modelDownloadProgress = 0;
  String modelStatus = 'برای شروع، مدل آفلاین را دانلود کن';

  static const String modelUrl =
      'https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/qwen2.5-0.5b-instruct-q4_k_m.gguf';
  static const String modelFileName = 'qwen2.5-0.5b-instruct-q4_k_m.gguf';

  Future<void> speakMessage(String text) async {
    try {
      await speech.stop();
      final languageAvailable = await speech.isLanguageAvailable('fa-IR');
      if (languageAvailable == false) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'صدای فارسی روی گوشی نصب یا فعال نیست. از تنظیمات «تبدیل متن به گفتار» زبان فارسی را نصب کن.',
              textDirection: TextDirection.rtl,
            ),
          ),
        );
        return;
      }

      await speech.setLanguage('fa-IR');
      await speech.setSpeechRate(0.45);
      await speech.setVolume(1.0);
      await speech.setPitch(1.0);
      await speech.awaitSpeakCompletion(true);
      final result = await speech.speak(text);

      if (result == 0 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'موتور گفتار نتوانست صدا را پخش کند. صدای رسانه و موتور تبدیل متن به گفتار گوشی را بررسی کن.',
              textDirection: TextDirection.rtl,
            ),
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'خطای پخش صدا: $error',
            textDirection: TextDirection.rtl,
          ),
        ),
      );
    }
  }

  Future<void> downloadAndLoadModel() async {
    if (isModelBusy || isModelReady) return;
    setState(() {
      isModelBusy = true;
      modelDownloadProgress = 0;
      modelStatus = 'در حال آماده‌سازی مدل هوش مصنوعی...';
    });

    try {
      final directory = await getApplicationSupportDirectory();
      final modelPath = '${directory.path}/$modelFileName';
      final modelFile = File(modelPath);

      if (!await modelFile.exists() || await modelFile.length() < 100000000) {
        setState(() => modelStatus = 'در حال دانلود مدل ۴۹۱ مگابایتی...');
        await Dio().download(
          modelUrl,
          modelPath,
          deleteOnError: true,
          onReceiveProgress: (received, total) {
            if (total > 0 && mounted) {
              setState(() {
                modelDownloadProgress = received / total;
                modelStatus =
                    'دانلود مدل: ${(modelDownloadProgress * 100).toStringAsFixed(0)}٪';
              });
            }
          },
          options: Options(
            followRedirects: true,
            receiveTimeout: const Duration(minutes: 30),
            sendTimeout: const Duration(minutes: 2),
          ),
        );
      } else {
        setState(() => modelStatus = 'مدل پیدا شد؛ در حال بارگذاری...');
      }

      final modelSize = await modelFile.length();
      if (modelSize < 450000000) {
        await modelFile.delete();
        throw Exception('دانلود مدل کامل نشده است؛ دوباره با اینترنت پایدار امتحان کن.');
      }

      setState(() => modelStatus = 'در حال بررسی حافظه آزاد گوشی...');
      final device = await llama.detectGpu();
      final freeRamMb = device.freeRamBytes ~/ (1024 * 1024);
      if (freeRamMb < 900) {
        if (!mounted) return;
        setState(() {
          modelStatus =
              'حافظه آزاد گوشی فقط $freeRamMb مگابایت است. برنامه را ببند، برنامه‌های دیگر را ببند و دوباره تلاش کن.';
        });
        return;
      }

      setState(() => modelStatus =
          'مدل دانلود شد؛ در حال بارگذاری با حالت کم‌مصرف (حافظه آزاد: $freeRamMb مگابایت)...');
      await llama.loadModel(
        modelPath: modelPath,
        threads: 2,
        contextSize: 1024,
        gpuLayers: 0,
      );

      if (!mounted) return;
      setState(() {
        isModelReady = true;
        modelStatus = 'هوش مصنوعی آفلاین آماده است 💗';
        modelDownloadProgress = 1;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        isModelReady = false;
        modelStatus = 'خطا در آماده‌سازی مدل: $error';
      });
    } finally {
      if (mounted) setState(() => isModelBusy = false);
    }
  }

  Future<void> sendMessage() async {
    final text = controller.text.trim();
    if (text.isEmpty || isGenerating) return;

    if (!isModelReady) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'اول مدل هوش مصنوعی آفلاین را از بالای صفحه دانلود و آماده کن.',
            textDirection: TextDirection.rtl,
          ),
        ),
      );
      return;
    }

    setState(() {
      messages.add(text);
      messages.add('');
      conversation.add(ChatMessage(role: 'user', content: text));
      isGenerating = true;
    });
    controller.clear();

    final assistantIndex = messages.length - 1;
    final recentConversation = conversation.length > 10
        ? conversation.sublist(conversation.length - 10)
        : List<ChatMessage>.from(conversation);
    final chatMessages = <ChatMessage>[
      ChatMessage(
        role: 'system',
        content:
            'تو دستیار مامان هستی؛ یک دستیار فارسی‌زبان، مهربان، دقیق و مفید. '
            'همیشه به فارسی روان پاسخ بده. اگر پاسخ را نمی‌دانی، صادقانه بگو. '
            'برای دستور غذا و نظافت، راهنمایی کوتاه و مرحله‌به‌مرحله بده.',
      ),
      ...recentConversation,
    ];

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scrollController.hasClients) {
        scrollController.animateTo(
          scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });

    var reply = '';
    try {
      await for (final token in llama.generateChat(
        messages: chatMessages,
        template: 'chatml',
        maxTokens: 256,
        temperature: 0.7,
        repeatPenalty: 1.15,
      )) {
        reply += token;
        if (!mounted) return;
        setState(() => messages[assistantIndex] = reply);
      }

      if (reply.trim().isEmpty) {
        reply = 'ببخش مامانی، نتونستم جواب بسازم. دوباره امتحان کن.';
        if (mounted) setState(() => messages[assistantIndex] = reply);
      }
      conversation.add(ChatMessage(role: 'assistant', content: reply));
      await speakMessage(reply);
    } catch (error) {
      if (mounted) {
        setState(() {
          messages[assistantIndex] = 'خطا در پاسخ‌گویی هوش مصنوعی: $error';
        });
      }
    } finally {
      if (mounted) setState(() => isGenerating = false);
    }
  }

  Future<void> confirmExit() async {
    if (exitPending) return;
    setState(() => exitPending = true);

    await Future.delayed(const Duration(seconds: 2));
    if (!mounted) return;

    setState(() => exitPending = false);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text(
          'مامان می‌خوای از پیشم بری؟ 🥺',
          textAlign: TextAlign.center,
          textDirection: TextDirection.rtl,
        ),
        actionsAlignment: MainAxisAlignment.spaceEvenly,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('نه 💗'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              SystemNavigator.pop();
            },
            child: const Text('بله'),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    controller.dispose();
    scrollController.dispose();
    speech.stop();
    llama.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFF3F8),
      appBar: AppBar(
        title: const Text('همیشه کنار مامان 🌷'),
        centerTitle: true,
        backgroundColor: const Color(0xFFFFD8E9),
        actions: [
          IconButton(
            onPressed: isModelBusy || isModelReady ? null : downloadAndLoadModel,
            tooltip: isModelReady ? 'مدل آماده است' : 'دانلود هوش مصنوعی آفلاین',
            icon: isModelBusy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    isModelReady ? Icons.memory_rounded : Icons.download_rounded,
                    color: isModelReady ? Colors.green : Colors.pink,
                  ),
          ),
          IconButton(
            onPressed: exitPending ? null : confirmExit,
            icon: exitPending
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.logout),
            tooltip: 'خروج',
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Color(0xFFFFF5FA),
              Color(0xFFF7D6E8),
              Color(0xFFFFEAD9),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Column(
          children: [
            Container(
              width: double.infinity,
              margin: const EdgeInsets.all(16),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [
                    Color(0xFFFFD2E5),
                    Color(0xFFD98AB3),
                    Color(0xFFB85D91),
                  ],
                ),
                borderRadius: BorderRadius.circular(28),
                boxShadow: [
                  BoxShadow(
                    color: Colors.pink.withOpacity(0.3),
                    blurRadius: 18,
                    offset: const Offset(0, 9),
                  ),
                ],
              ),
              child: const Column(
                children: [
                  Icon(Icons.favorite, color: Colors.white, size: 50),
                  SizedBox(height: 10),
                  Text(
                    'همیشه کنار مامان',
                    style: TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF713451),
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'با عشق، برای مهربون‌ترین مامان دنیا 💗',
                    style: TextStyle(color: Colors.white),
                  ),
                ],
              ),
            ),
            if (!isModelReady) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: [
                    Text(
                      modelStatus,
                      textDirection: TextDirection.rtl,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Color(0xFF874766)),
                    ),
                    if (isModelBusy || modelDownloadProgress > 0)
                      LinearProgressIndicator(value: modelDownloadProgress == 0 ? null : modelDownloadProgress),
                    const SizedBox(height: 8),
                    if (!isModelBusy)
                      FilledButton.icon(
                        onPressed: downloadAndLoadModel,
                        icon: const Icon(Icons.download),
                        label: const Text('دانلود و آماده‌سازی هوش مصنوعی آفلاین'),
                      ),
                  ],
                ),
              ),
            ],
            Expanded(
              child: messages.isEmpty
                  ? const Center(
                      child: Text(
                        'سلام مامانی جان! 🌸\nمن همیشه کنارتم.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 21,
                          color: Color(0xFF874766),
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: scrollController,
                      padding: const EdgeInsets.all(12),
                      itemCount: messages.length,
                      itemBuilder: (context, index) {
                        return Align(
                          alignment: index.isEven
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 5),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: index.isEven
                                  ? const Color(0xFFFFD7E8)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(18),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.pink.withOpacity(0.1),
                                  blurRadius: 8,
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    messages[index],
                                    textDirection: TextDirection.rtl,
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'خواندن پیام با صدا',
                                  onPressed: () => speakMessage(messages[index]),
                                  icon: const Icon(
                                    Icons.volume_up_rounded,
                                    color: Colors.pink,
                                    size: 21,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: controller,
                      textDirection: TextDirection.rtl,
                      decoration: InputDecoration(
                        hintText: 'پیامت رو بنویس مامانی...',
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onSubmitted: (_) => sendMessage(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: isGenerating ? null : sendMessage,
                    icon: const Icon(Icons.send_rounded),
                    color: Colors.pink,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
