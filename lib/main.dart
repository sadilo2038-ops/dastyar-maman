import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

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
  final List<String> messages = [];
  final List<Map<String, String>> conversation = [];
  bool exitPending = false;
  bool isGenerating = false;
  static const String chatApiUrl =
      'https://YOUR-VERCEL-PROJECT.vercel.app/api/chat';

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

  Future<void> sendMessage() async {
    final text = controller.text.trim();
    if (text.isEmpty || isGenerating) return;

    setState(() {
      messages.add(text);
      messages.add('');
      conversation.add({'role': 'user', 'content': text});
      isGenerating = true;
    });
    controller.clear();

    final assistantIndex = messages.length - 1;
    final recentConversation = conversation.length > 10
        ? conversation.sublist(conversation.length - 10)
        : List<Map<String, String>>.from(conversation);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scrollController.hasClients) {
        scrollController.animateTo(
          scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });

    try {
      // Give the assistant a natural two-second pause before replying.
      await Future.delayed(const Duration(seconds: 2));
      if (!mounted) return;

      final response = await Dio().post(
        chatApiUrl,
        data: {'messages': recentConversation},
        options: Options(
          contentType: Headers.jsonContentType,
          receiveTimeout: const Duration(seconds: 70),
          sendTimeout: const Duration(seconds: 20),
        ),
      );

      final reply = response.data is Map
          ? (response.data['reply']?.toString() ?? '')
          : '';
      if (reply.trim().isEmpty) {
        throw Exception('پاسخ خالی از سرور دریافت شد.');
      }

      if (!mounted) return;
      setState(() {
        messages[assistantIndex] = reply;
        conversation.add({'role': 'assistant', 'content': reply});
      });
      await speakMessage(reply);
    } on DioException catch (error) {
      final serverMessage = error.response?.data is Map
          ? error.response?.data['error']?.toString()
          : null;
      final message = serverMessage ??
          (error.type == DioExceptionType.connectionTimeout ||
                  error.type == DioExceptionType.receiveTimeout
              ? 'پاسخ‌گویی طول کشید؛ اینترنت را بررسی کن و دوباره بفرست.'
              : 'اتصال به سرور برقرار نشد. آدرس سرور و اینترنت را بررسی کن.');
      if (mounted) {
        setState(() => messages[assistantIndex] = message);
      }
    } catch (error) {
      if (mounted) {
        setState(() => messages[assistantIndex] = 'خطا در پاسخ‌گویی: $error');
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
          'مامانی مطمعنی میخوای از پیشم بری🥺',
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
