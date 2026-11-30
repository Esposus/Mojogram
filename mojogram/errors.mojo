"""Errors from a Telegram Bot API request."""


@fieldwise_init
struct TelegramError(Movable, Writable):
    """Carries a safe diagnostic and any available API status information."""

    var kind: String
    var method: String
    var http_status: Int
    var code: Optional[Int]
    var description: String
    var retry_after: Int

    def is_rate_limit(self) -> Bool:
        return self.http_status == 429 or self.code.or_else(0) == 429

    def is_retryable(self) -> Bool:
        var code = self.code.or_else(0)
        return (
            self.kind == "transport"
            or self.is_rate_limit()
            or (500 <= self.http_status < 600)
            or (500 <= code < 600)
        )

    def write_to(self, mut writer: Some[Writer]) raises:
        writer.write(t"{self.method}: {self.kind}: {self.description}")
        if self.http_status != 0:
            writer.write(t" (HTTP {self.http_status})")
        if self.code:
            writer.write(t" (Telegram {self.code.value()})")
