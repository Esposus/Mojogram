from std.testing import TestSuite, assert_equal, assert_false, assert_true

from emberjson import from_json
from mojogram import DialogState, MemoryStorage, MessageFilter, Update, parse_command


def test_command_boundaries_and_arguments() raises:
    var parsed = parse_command("/START@MyBot\tпривет мир")
    assert_equal(parsed.value().name, "start")
    assert_equal(parsed.value().username, "mybot")
    assert_equal(parsed.value().arguments, "привет мир")
    var different = parse_command("/start123")
    assert_equal(different.value().name, "start123")
    assert_false(parse_command("/start!"))
    assert_false(parse_command("/start@"))
    assert_false(parse_command(" /start"))


def is_even_update(update: Update) -> Bool:
    return update.update_id % 2 == 0


def test_message_filters_compose() raises:
    var update = from_json[Update](
        """
        {"update_id":100,"message":{"message_id":42,"text":"hello",
          "chat":{"id":42,"type":"private"},"from":{"id":7,"is_bot":false,"first_name":"Ada"}}}
    """
    )
    assert_true(
        MessageFilter(
            text="hello", chat_id=42, user_id=7, predicate=is_even_update
        ).matches(update)
    )
    assert_false(MessageFilter(text="other").matches(update))
    assert_false(MessageFilter(chat_id=10).matches(update))
    assert_false(MessageFilter(user_id=8).matches(update))
    update.update_id = 101
    assert_false(MessageFilter(predicate=is_even_update).matches(update))
    assert_false(MessageFilter().matches(Update()))


def test_dialog_state_isolated_and_clearable() raises:
    var storage = MemoryStorage()
    var data: Dict[String, String] = {"name": "Ada"}
    storage.set(1, 2, 3, DialogState("confirm", data^))
    var state = storage.get(1, 2, 3)
    assert_equal(state.value().step, "confirm")
    assert_equal(state.value().data["name"], "Ada")
    assert_false(storage.get(9, 2, 3))
    assert_false(storage.get(1, 9, 3))
    assert_false(storage.get(1, 2, 9))
    storage.clear(1, 2, 3)
    assert_false(storage.get(1, 2, 3))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
