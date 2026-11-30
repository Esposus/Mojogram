from std.os import getenv
from std.time import time

from mojogram import Bot, Dispatcher, Polling, Router, Update
from mojogram.message_options import BotCommand


def start(mut bot: Bot, update: Update) raises:
    ref message = update.message.value()
    _ = bot.send_message(message.chat.id, "Выберите /help в меню команд.")


def show_help(mut bot: Bot, update: Update) raises:
    ref message = update.message.value()
    _ = bot.send_chat_action(message.chat.id)
    # Simulate work such as retrieving help from a remote service.
    time.sleep(2.0)
    _ = bot.send_message(message.chat.id, "/start — начать, /help — помощь.")


def main() raises:
    var token = getenv("TOKEN")
    if token == "":
        raise Error("Set the TOKEN environment variable")

    var bot = Bot(token^)
    _ = bot.set_my_commands(
        [BotCommand("start", "Запустить бота"), BotCommand("help", "Показать помощь")]
    )
    var router = Router()
    router.on_command("start", start)
    router.on_command("help", show_help)
    var dispatcher = Dispatcher()
    dispatcher.include_router(router^)
    var polling = Polling(bot^, dispatcher^)
    polling.start()
