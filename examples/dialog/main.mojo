from std.os import getenv

from examples.dialog import cancel_dialog, handle_text, start_dialog
from mojogram import Bot, Dispatcher, Polling, Router


def main() raises:
    var token = getenv("TOKEN")
    if token == "":
        raise Error("Set the TOKEN environment variable")
    var router = Router()
    router.on_command("start", start_dialog)
    router.on_command("cancel", cancel_dialog)
    router.on_message(handle_text)
    var dispatcher = Dispatcher()
    dispatcher.include_router(router^)
    var polling = Polling(Bot(token^), dispatcher^)
    polling.start()
