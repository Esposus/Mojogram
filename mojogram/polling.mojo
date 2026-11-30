from std.time import time

from .client import Bot
from .dispatcher import Dispatcher
from .errors import TelegramError
from .types import Update


comptime StopCondition = def() thin -> Bool


struct PollingOptions(Copyable):
    """Limits the blocking request and the retries for each fetch."""

    var timeout_seconds: Int
    var max_retries: Int
    var max_retry_delay: Int
    var max_batches: Int
    var should_stop: Optional[StopCondition]

    def __init__(
        out self,
        *,
        timeout_seconds: Int = 30,
        max_retries: Int = 3,
        max_retry_delay: Int = 60,
        max_batches: Int = -1,
        should_stop: Optional[StopCondition] = None,
    ):
        self.timeout_seconds = timeout_seconds
        self.max_retries = max_retries
        self.max_retry_delay = max_retry_delay
        self.max_batches = max_batches
        self.should_stop = should_stop


struct Polling:
    """Owns the bot and dispatcher for sequential long polling."""

    var bot: Bot
    var dispatcher: Dispatcher
    var _offset: Int
    var _username: String

    def __init__(out self, var bot: Bot, var dispatcher: Dispatcher):
        self.bot = bot^
        self.dispatcher = dispatcher^
        self._offset = 0
        self._username = ""

    def next_offset(self) -> Int:
        """Returns the first unconfirmed offset for the next request."""
        return self._offset

    def _stopping(self, options: PollingOptions) -> Bool:
        if options.should_stop:
            return options.should_stop.value()()
        return False

    def _fetch(
        mut self, offset: Int, options: PollingOptions
    ) raises TelegramError -> List[Update]:
        var delay = 1
        for attempt in range(options.max_retries + 1):
            try:
                return self.bot.get_updates(offset, options.timeout_seconds)
            except err:
                if attempt == options.max_retries or not err.is_retryable():
                    raise err^
                var wait = delay
                if err.is_rate_limit() and err.retry_after > 0:
                    if err.retry_after > options.max_retry_delay:
                        raise err^
                    wait = err.retry_after
                for _ in range(wait):
                    if self._stopping(options):
                        return List[Update]()
                    time.sleep(1.0)
                delay = min(options.max_retry_delay, delay * 2)
        return List[Update]()

    def _dispatch_batch(
        mut self, updates: List[Update], options: PollingOptions
    ) raises:
        for update in updates:
            if self._stopping(options):
                return
            _ = self.dispatcher.dispatch(self.bot, update, self._username)
            self._offset = update.update_id + 1

    def start(
        mut self,
        skip_updates: Bool = False,
        *,
        options: PollingOptions = PollingOptions(),
    ) raises:
        """Receives updates until stopped, limited, or a request/handler fails.

        A failed handler leaves its update and the rest of the batch unconfirmed.
        When requested on initial start, Telegram's negative offset discards
        older pending updates and this loop skips the last returned update too.
        The stop condition is checked between blocking HTTP requests, during
        backoff, and between updates.
        """
        if (
            options.timeout_seconds < 0
            or options.timeout_seconds > 60
            or options.max_retries < 0
            or options.max_retries > 10
            or options.max_retry_delay < 1
            or options.max_retry_delay > 3600
            or options.max_batches < -1
        ):
            raise Error("Invalid polling options")
        if options.max_batches == 0 or self._stopping(options):
            return

        var me = self.bot.get_me()
        self._username = me.username.or_else("")
        var skip_pending = skip_updates and self._offset == 0
        var batches = 0

        while not self._stopping(options):
            if options.max_batches >= 0 and batches >= options.max_batches:
                return
            var updates = self._fetch(-1 if skip_pending else self._offset, options)
            batches += 1
            if self._stopping(options):
                return
            if skip_pending:
                for update in updates:
                    self._offset = update.update_id + 1
                skip_pending = False
                continue
            self._dispatch_batch(updates, options)
