from std.os import getenv
from std.testing import assert_equal, assert_true

from mojogram.client import Bot
from mojogram.context import MessageContext
from mojogram.message_options import (
    BotCommand,
    ChatId,
    ParseMode,
    ReplyParameters,
    TextOptions,
    escape_html,
)
from mojogram.types import Message


def test_text_messages(mut bot: Bot) raises:
    assert_equal(bot.send_message(42, "plain 2 < 3").message_id, 99)
    var channel = ChatId("@fixture_channel")
    var escaped = escape_html('русский <&> "test"')
    assert_equal(escaped, "русский &lt;&amp;&gt; &quot;test&quot;")
    var html = "<b>" + escaped + "</b>"
    var options = TextOptions(parse_mode=ParseMode.HTML, disable_notification=False)
    _ = bot.send_message(channel, html, options=options)
    _ = bot.reply_text(42, 7, "legacy reply")
    _ = bot.reply_text(
        42,
        ReplyParameters(8, allow_sending_without_reply=True, quote="quoted"),
        "explicit reply",
        options=TextOptions(parse_mode=ParseMode.HTML),
    )
    _ = bot.send_message(
        42, "cross-chat reply", reply_parameters=ReplyParameters(9, chat_id=channel.copy())
    )
    _ = bot.edit_message_text(channel, 99, "<b>edited</b>", parse_mode=ParseMode.HTML)
    assert_true(bot.delete_message(channel, 99))

    var has_reply_conflict = False
    try:
        _ = bot.send_message(
            42, "conflict", reply_to=8, reply_parameters=ReplyParameters(9)
        )
    except error:
        assert_equal(error.kind, "input")
        assert_equal(error.method, "sendMessage")
        has_reply_conflict = True
    assert_true(has_reply_conflict)


def test_chat_actions(mut bot: Bot) raises:
    var commands: List[BotCommand] = [
        BotCommand("start", "Start the bot"),
        BotCommand("help", "Show help"),
    ]
    assert_true(bot.set_my_commands(commands))
    assert_true(bot.set_my_commands(List[BotCommand]()))
    assert_true(bot.send_chat_action(42))
    assert_true(
        bot.send_chat_action(ChatId("@fixture_group"), "upload_photo", message_thread_id=17)
    )
    try:
        _ = bot.send_chat_action(42, "rejected")
    except error:
        assert_equal(error.kind, "api")
        assert_equal(error.method, "sendChatAction")
        assert_equal(error.http_status, 400)
        assert_equal(error.description, "Bad action")
        return
    raise Error("Expected a Telegram error for the rejected action")


def test_message_context(mut bot: Bot) raises:
    var incoming = Message()
    incoming.chat.id = -1009876543210
    incoming.message_id = 7
    var context = MessageContext(bot, incoming)
    assert_equal(context.answer("context answer").text.value(), "context answer")
    assert_equal(context.reply("context reply").text.value(), "context reply")


def main() raises:
    var api_base = getenv("MOJOGRAM_TEST_API_BASE")
    if api_base == "":
        raise Error("Run with tests/mock_text_api.py")
    var bot = Bot("TEST_ONLY", api_base=api_base)
    test_text_messages(bot)
    test_chat_actions(bot)
    test_message_context(bot)
