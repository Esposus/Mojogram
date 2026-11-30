from std.os import getenv
from std.pathlib import Path
from std.testing import assert_equal, assert_false, assert_true

from emberjson import from_json
from examples.dialog import cancel_dialog, handle_text, start_dialog
from examples.menu import show_status

from mojogram import (
    Bot,
    Dispatcher,
    InlineKeyboardButton,
    InlineKeyboardMarkup,
    MessageFilter,
    Polling,
    PollingOptions,
    Router,
    Update,
)


def start_handler(mut bot: Bot, update: Update) raises:
    ref message = update.message.value()
    _ = bot.send_message(message.chat.id, "command")


def fail_handler(mut bot: Bot, update: Update) raises:
    raise Error("handler fixture failure")


def echo_handler(mut bot: Bot, update: Update) raises:
    ref message = update.message.value()
    if message.document:
        _ = bot.send_document(message.chat.id, message.document.value().file_id)
    else:
        _ = bot.send_message(message.chat.id, message.text.or_else("media"))


def callback_handler(mut bot: Bot, update: Update) raises:
    ref callback = update.callback_query.value()
    _ = bot.answer_callback_query(callback.id, text="ack")
    ref message = callback.message.value()
    _ = bot.edit_message_text(message.chat.id, message.message_id, "clicked")


def stop_immediately() -> Bool:
    return True


def stop_on_file() -> Bool:
    return Path(getenv("MOJOGRAM_TEST_STOP_PATH")).exists()


def test_requests(mut bot: Bot, upload_path: String) raises:
    var me = bot.get_me()
    assert_equal(me.username.value(), "FixtureBot")
    var identity = bot.get_me_info()
    assert_equal(identity.active_usernames.value()[0], "FixtureAlias")
    var row: List[InlineKeyboardButton] = [InlineKeyboardButton("Press", "status")]
    var rows: List[List[InlineKeyboardButton]] = [row^]
    var message = bot.send_message(
        42, "hello", keyboard=InlineKeyboardMarkup(rows^), reply_to=7
    )
    assert_equal(message.message_id, 99)
    assert_equal(message.text.value(), "hello")
    assert_equal(bot.reply_text(42, 8, "reply").message_id, 99)
    assert_true(bot.delete_message(42, 99))
    _ = bot.send_photo(42, "photo-id", caption="caption")
    _ = bot.upload_document(42, upload_path, filename="sample.bin")
    var bytes = bot.download_file("doc-id", max_bytes=64)
    assert_equal(len(bytes), 4)
    assert_equal(Int(bytes[2]), 255)
    try:
        _ = bot.download_file("unknown-size", max_bytes=2)
    except error:
        assert_equal(error.method, "download")
        return
    raise Error("oversize download unexpectedly succeeded")


def dialog_message(user_id: Int, text: String) raises -> Update:
    return from_json[Update](
        String(
            t'{{"update_id":1,"message":{{"message_id":54,"chat":{{"id":42,"type":"private"}},'
            t'"from":{{"id":{user_id},"is_bot":false,"first_name":"Test"}},"text":"{text}"}}}}'
        )
    )


def test_dialog(mut bot: Bot) raises:
    var bot_id = bot.user_id.value()
    start_dialog(bot, dialog_message(7, "/start"))
    assert_equal(bot.dialogs.get(bot_id, 42, 7).value().step, "name")
    handle_text(bot, dialog_message(8, "Ignored user"))
    assert_false(bot.dialogs.get(bot_id, 42, 8))
    handle_text(bot, dialog_message(7, "Ada"))
    assert_equal(bot.dialogs.get(bot_id, 42, 7).value().step, "confirm")
    handle_text(bot, dialog_message(7, "да"))
    assert_false(bot.dialogs.get(bot_id, 42, 7))
    start_dialog(bot, dialog_message(7, "/start"))
    cancel_dialog(bot, dialog_message(7, "/cancel"))
    assert_false(bot.dialogs.get(bot_id, 42, 7))


def test_polling(var bot: Bot) raises:
    var router = Router()
    router.on_message(
        fail_handler, filter=MessageFilter(text="fail", chat_id=42, user_id=7)
    )
    router.on_message(echo_handler)
    router.on_callback(callback_handler, data="status")
    router.on_callback(show_status, data="menu")
    var commands = Router()
    commands.on_command("start", start_handler)
    var dispatcher = Dispatcher()
    dispatcher.include_router(router^)
    dispatcher.include_router(commands^)
    var polling = Polling(bot^, dispatcher^)

    polling.start(options=PollingOptions(should_stop=stop_immediately))
    assert_equal(polling.next_offset(), 0)

    var options = PollingOptions(timeout_seconds=1, max_batches=1)
    var failed = False
    try:
        polling.start(options=options)
    except:
        failed = True
    assert_true(failed)
    assert_equal(polling.next_offset(), 103)
    polling.start(options=options)
    assert_equal(polling.next_offset(), 112)
    assert_equal(polling.bot.client.timeout.total.value(), 90.0)


def test_skip_and_permanent_error(api_base: String) raises:
    var polling = Polling(Bot("TEST_ONLY", api_base=api_base), Dispatcher())
    var options = PollingOptions(timeout_seconds=1, max_batches=2)
    polling.start(skip_updates=True, options=options)
    assert_equal(polling.next_offset(), 201)
    try:
        polling.start(options=options)
    except error:
        assert_equal(polling.next_offset(), 201)
        assert_true("Check the bot token" in String(error))
        return
    raise Error("permanent error unexpectedly retried")


def test_polling_conflict(api_base: String) raises:
    var polling = Polling(Bot("TEST_ONLY", api_base=api_base), Dispatcher())
    try:
        polling.start(options=PollingOptions(timeout_seconds=1, max_batches=1))
    except error:
        assert_equal(polling.next_offset(), 0)
        assert_true("active webhook or another polling instance" in String(error))
        return
    raise Error("polling conflict unexpectedly retried")


def test_stop_during_retry_delay(api_base: String) raises:
    var polling = Polling(Bot("TEST_ONLY", api_base=api_base), Dispatcher())
    polling.start(
        options=PollingOptions(
            timeout_seconds=1, max_batches=1, should_stop=stop_on_file
        )
    )
    assert_equal(polling.next_offset(), 0)
    assert_true(stop_on_file())


def test_poll_request_http_timeout(api_base: String) raises:
    var bot = Bot("TEST_ONLY", api_base=api_base)
    try:
        _ = bot.get_updates(timeout_seconds=0)
    except error:
        assert_equal(error.kind, "transport")
        assert_equal(bot.client.timeout.total.value(), 90.0)
        return
    raise Error("slow response should exceed the polling HTTP deadline")


def main() raises:
    var api_base = getenv("MOJOGRAM_TEST_API_BASE")
    var upload_path = getenv("MOJOGRAM_TEST_UPLOAD_FILE")
    if api_base == "" or upload_path == "":
        raise Error("Run this test through tests/mock_telegram.py")
    var bot = Bot("TEST_ONLY", api_base=api_base)
    test_requests(bot, upload_path)
    test_dialog(bot)
    test_polling(bot^)
    test_skip_and_permanent_error(api_base)
    test_polling_conflict(api_base)
    test_stop_during_retry_delay(api_base)
    test_poll_request_http_timeout(api_base)
