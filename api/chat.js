export default async function handler(req, res) {
  res.setHeader("Access-Control-Allow-Origin", "*");
  res.setHeader("Access-Control-Allow-Methods", "POST, OPTIONS");
  res.setHeader("Access-Control-Allow-Headers", "Content-Type");

  if (req.method === "OPTIONS") return res.status(204).end();
  if (req.method !== "POST") {
    return res.status(405).json({ error: "فقط درخواست POST مجاز است." });
  }

  const apiKey = process.env.OPENAI_API_KEY;
  if (!apiKey) {
    return res.status(503).json({
      error: "اتصال هوش مصنوعی هنوز روی سرور تنظیم نشده است."
    });
  }

  const messages = req.body?.messages;
  if (!Array.isArray(messages) || messages.length === 0) {
    return res.status(400).json({ error: "پیام معتبری دریافت نشد." });
  }

  const safeMessages = messages
    .filter((item) =>
      item &&
      (item.role === "user" || item.role === "assistant") &&
      typeof item.content === "string"
    )
    .slice(-12)
    .map((item) => ({
      role: item.role,
      content: item.content.slice(0, 6000)
    }));

  if (safeMessages.length === 0) {
    return res.status(400).json({ error: "متن پیام خالی است." });
  }

  try {
    const response = await fetch("https://api.openai.com/v1/responses", {
      method: "POST",
      headers: {
        "Authorization": `Bearer ${apiKey}`,
        "Content-Type": "application/json"
      },
      body: JSON.stringify({
        model: "gpt-6.3-astra",
        instructions:
          "تو دستیار مامان هستی؛ یک دستیار فارسی‌زبان، مهربان، دقیق و مفید. " +
          "همیشه به فارسی روان پاسخ بده. برای غذا و نظافت راهنمایی کوتاه و مرحله‌به‌مرحله بده.",
        input: safeMessages,
        max_output_tokens: 700,
        store: false
      }),
      signal: AbortSignal.timeout(60000)
    });

    const data = await response.json();

    if (!response.ok) {
      console.error("OpenAI API error:", response.status, data);
      return res.status(502).json({
        error: "سرویس هوش مصنوعی پاسخ نداد. تنظیمات اتصال را بررسی کنید."
      });
    }

    const answer = (data.output || [])
      .filter((item) => item.type === "message")
      .flatMap((item) => item.content || [])
      .filter((item) => item.type === "output_text")
      .map((item) => item.text)
      .join("\n")
      .trim();

    if (!answer) {
      return res.status(502).json({ error: "پاسخ خالی از هوش مصنوعی دریافت شد." });
    }

    return res.status(200).json({ reply: answer });
  } catch (error) {
    console.error("Chat proxy error:", error);
    return res.status(504).json({
      error: "ارتباط با هوش مصنوعی برقرار نشد. اینترنت را بررسی کنید."
    });
  }
}
