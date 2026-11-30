from std.logger import Level, Logger
from std.time import time

from .client import Bot
from .dispatcher import Dispatcher
from .errors import TelegramError
from .types import BotFullInfo, Update


comptime StopCondition = def() thin -> Bool
comptime logger = Logger[Level.INFO](prefix="[mojogram.polling] ")


struct PollingOptions(Copyable):
    """Limits the blocking request and the retries for each fetch."""

    var timeout_seconds: Int
    var max_retries: Int
    var max_retry_delay: Int
    var max_batches: Int
    var should_stop: Optional[StopCondition]
    var log_events: Bool

    def __init__(
        out self,
        *,
        timeout_seconds: Int = 30,
        max_retries: Int = 3,
        max_retry_delay: Int = 60,
        max_batches: Int = -1,
        should_stop: Optional[StopCondition] = None,
        log_events: Bool = True,
    ):
        self.timeout_seconds = timeout_seconds
        self.max_retries = max_retries
        self.max_retry_delay = max_retry_delay
        self.max_batches = max_batches
        self.should_stop = should_stop
        self.log_events = log_events

    def stopping(self) -> Bool:
        if self.should_stop:
            return self.should_stop.value()()
        return False


def _polling_error(var error: TelegramError) -> TelegramError:
    if error.http_status == 401 or error.code.or_else(0) == 401:
        error.description += ". Check the bot token and restart polling."
    elif error.http_status == 409 or error.code.or_else(0) == 409:
        error.description += (
            ". Check for an active webhook or another polling instance."
        )
    return error^


def _request_with_retry[Args: AnyType, T: Movable & Deinitable, //](
    mut bot: Bot,
    options: PollingOptions,
    request: def(mut Bot, Args) raises TelegramError thin -> T,
    args: Args,
) raises TelegramError -> Optional[T]:
    var delay = 1
    for attempt in range(options.max_retries + 1):
        if options.stopping():
            return None
        try:
            return request(bot, args)
        except error:
            if attempt == options.max_retries or not error.is_retryable():
                raise _polling_error(error^)
            if error.is_rate_limit() and error.retry_after > options.max_retry_delay:
                raise error^
            var wait = delay
            if error.is_rate_limit() and error.retry_after > 0:
                wait = error.retry_after
            if options.log_events:
                logger.info(t"Retrying {error.method} in {wait}s")
            for _ in range(wait):
                if options.stopping():
                    return None
                time.sleep(1.0)
            delay = min(options.max_retry_delay, delay * 2)
    return None


struct Polling:
    """Owns the bot and dispatcher for sequential long polling."""

    var bot: Bot
    var dispatcher: Dispatcher
    var _offset: Int
    var _username: String
    var _usernames: List[String]

    def __init__(out self, var bot: Bot, var dispatcher: Dispatcher):
        self.bot = bot^
        self.dispatcher = dispatcher^
        self._offset = 0
        self._username = ""
        self._usernames = List[String]()

    def next_offset(self) -> Int:
        """Returns the first unconfirmed offset for the next request."""
        return self._offset

    def _dispatch_batch(
        mut self, updates: List[Update], options: PollingOptions
    ) raises:
        for update in updates:
            if options.stopping():
                return
            try:
                _ = self.dispatcher.dispatch(
                    self.bot, update, self._username, self._usernames
                )
            except error:
                if options.log_events:
                    logger.info(t"Dispatch failed at update_id={update.update_id}")
                raise error^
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
        if options.max_batches == 0:
            return

        try:
            self._run(skip_updates, options)
        finally:
            if options.log_events:
                logger.info(t"Polling stopped at offset={self._offset}")

    def _run(mut self, skip_updates: Bool, options: PollingOptions) raises:
        def identify(
            mut bot: Bot, startup_timeout: Float64
        ) raises TelegramError -> BotFullInfo:
            return bot.get_me_info(total_timeout=startup_timeout)

        def fetch(
            mut bot: Bot, cursor: Tuple[Int, Int]
        ) raises TelegramError -> List[Update]:
            return bot.get_updates(cursor[0], cursor[1])

        var identity = _request_with_retry(self.bot, options, identify, 10.0)
        if not identity:
            return
        ref me = identity.value()
        self._username = me.username.or_else("")
        self._usernames = me.active_usernames.copy().or_else(List[String]())
        var skip_pending = skip_updates and self._offset == 0
        var batches = 0

        while options.max_batches < 0 or batches < options.max_batches:
            var offset = -1 if skip_pending else self._offset
            var batch = _request_with_retry(
                self.bot, options, fetch, (offset, options.timeout_seconds)
            )
            if not batch or options.stopping():
                return
            batches += 1
            ref updates = batch.value()
            if skip_pending:
                for update in updates:
                    self._offset = update.update_id + 1
                skip_pending = False
                continue
            self._dispatch_batch(updates, options)
