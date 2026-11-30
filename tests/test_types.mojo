from std.testing import TestSuite, assert_equal, assert_false, assert_true

from emberjson import from_json
from mojogram.client import _decode_response
from mojogram.types import BotFullInfo, Update, User


def test_decodes_text_and_reply() raises:
    var update = from_json[Update](
        """
        {"update_id":100,"message":{"message_id":42,
          "chat":{"id":123,"type":"private"},"text":"hello",
          "reply_to_message":{"message_id":41,"chat":{"id":123,"type":"private"},"text":"original"}}}
    """
    )
    assert_equal(update.update_id, 100)
    ref message = update.message.value()
    assert_equal(message.message_id, 42)
    assert_equal(message.chat.id, 123)
    assert_equal(message.text.value(), "hello")
    assert_equal(message.reply_to_message.value().message_id, 41)


def test_decodes_photo_without_text() raises:
    var update = from_json[Update](
        """
        {"update_id":101,"message":{"message_id":43,
          "chat":{"id":123,"type":"private"},
          "photo":[{"file_id":"photo-id","file_unique_id":"unique","width":100,"height":200}]}}
    """
    )
    ref message = update.message.value()
    assert_false(message.text)
    assert_equal(message.photo.value()[0].file_id, "photo-id")


def test_decodes_document_without_text() raises:
    var update = from_json[Update](
        """
        {"update_id":102,"message":{"message_id":44,
          "chat":{"id":123,"type":"private"},"caption":"notes",
          "document":{"file_id":"doc-id","file_unique_id":"unique","file_name":"notes.txt"}}}
    """
    )
    ref message = update.message.value()
    assert_false(message.text)
    assert_equal(message.document.value().file_name.value(), "notes.txt")
    assert_equal(message.caption.value(), "notes")


def test_decodes_inline_callback_without_message() raises:
    var update = from_json[Update](
        """
        {"update_id":103,"callback_query":{"id":"cb",
          "from":{"id":123,"is_bot":false,"first_name":"Tester"},
          "inline_message_id":"inline","chat_instance":"chat","data":"status"}}
    """
    )
    assert_false(update.message)
    ref callback = update.callback_query.value()
    assert_equal(callback.id, "cb")
    assert_equal(callback.data.value(), "status")
    assert_false(callback.message)
    assert_false(callback.has_accessible_message())


def test_callback_distinguishes_accessible_and_deleted_messages() raises:
    var update = from_json[Update](
        """
        {"update_id":104,"callback_query":{"id":"cb",
          "from":{"id":123,"is_bot":false,"first_name":"Tester"},
          "message":{"chat":{"id":42,"type":"channel","is_direct_messages":true},
            "message_id":12,"date":0},
          "chat_instance":"chat","data":"status"}}
        """
    )
    ref callback = update.callback_query.value()
    assert_false(callback.has_accessible_message())
    assert_true(callback.message.value().chat.is_direct_messages.value())
    callback.message.value().date = 1_800_000_000
    assert_true(callback.has_accessible_message())


def test_get_me_supports_both_identity_payloads() raises:
    var legacy = _decode_response[BotFullInfo](
        200,
        '{"ok":true,"result":{"id":7,"is_bot":true,"first_name":"Mojo","username":"OldBot"}}',
        "getMe",
        "TEST_ONLY",
    )
    assert_equal(legacy.username.value(), "OldBot")
    assert_false(legacy.active_usernames)

    var current = _decode_response[BotFullInfo](
        200,
        """
        {"ok":true,"result":{"id":7,"is_bot":true,"first_name":"Mojo","username":"MainBot",
          "active_usernames":["MainBot","SecondBot"],"has_topic_sidebar":true,
          "can_join_groups":true,"needs_inline_query_location":false}}
        """,
        "getMe",
        "TEST_ONLY",
    )
    assert_equal(current.id, 7)
    assert_equal(current.active_usernames.value()[1], "SecondBot")
    assert_true(current.has_topic_sidebar.value())
    assert_true(current.can_join_groups.value())
    assert_false(current.needs_inline_query_location.value())


def test_get_me_optional_fields_and_missing_result() raises:
    var me = _decode_response[User](
        200,
        '{"ok":true,"result":{"id":7,"is_bot":true,"first_name":"Mojogram"}}',
        "getMe",
        "TEST_ONLY",
    )
    assert_equal(me.id, 7)
    assert_true(me.is_bot)
    assert_false(me.username)
    try:
        _ = _decode_response[User](200, '{"ok":true}', "getMe", "TEST_ONLY")
    except error:
        assert_equal(error.kind, "decode")
        assert_equal(error.description, "Missing result")
        return
    raise Error("expected missing Telegram result")


def test_api_error_redacts_token_and_reads_retry_after() raises:
    try:
        _ = _decode_response[User](
            429,
            (
                '{"ok":false,"error_code":429,"description":"rate limited: TEST_ONLY",'
                '"parameters":{"retry_after":2}}'
            ),
            "getMe",
            "TEST_ONLY",
        )
    except error:
        assert_equal(error.kind, "api")
        assert_equal(error.code.value(), 429)
        assert_equal(error.retry_after, 2)
        assert_equal(error.description, "rate limited: [REDACTED]")
        assert_true(error.is_retryable())
        return
    raise Error("expected Telegram rate limit")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
