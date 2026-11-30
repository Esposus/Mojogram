from std.os import getenv

from examples.menu import show_menu, show_status
from mojogram import Bot, Dispatcher, Polling, Router


def main() raises:
    var token = getenv("TOKEN")
    if token == "":
        raise Error("Set the TOKEN environment variable")
    var router = Router()
    router.on_command("start", show_menu)
    router.on_callback(show_status, data="status")
    var dispatcher = Dispatcher()
    dispatcher.include_router(router^)
    var polling = Polling(Bot(token^), dispatcher^)
    polling.start()
