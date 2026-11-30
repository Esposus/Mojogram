from mojogram import Bot, DialogState, Update


def start_dialog(mut bot: Bot, update: Update) raises:
    ref message = update.message.value()
    if not message.`from`:
        return
    bot.dialogs.set(
        bot.user_id.value(),
        message.chat.id,
        message.`from`.value().id,
        DialogState("name", Dict[String, String]()),
    )
    _ = bot.send_message(message.chat.id, "Как тебя зовут?")


def cancel_dialog(mut bot: Bot, update: Update) raises:
    ref message = update.message.value()
    if not message.`from`:
        return
    bot.dialogs.clear(bot.user_id.value(), message.chat.id, message.`from`.value().id)
    _ = bot.send_message(message.chat.id, "Диалог отменён.")


def handle_text(mut bot: Bot, update: Update) raises:
    ref message = update.message.value()
    if not message.text or not message.`from`:
        return
    var bot_id = bot.user_id.value()
    var user_id = message.`from`.value().id
    var chat_id = message.chat.id
    var state = bot.dialogs.get(bot_id, chat_id, user_id)
    if not state:
        return
    ref text = message.text.value()
    if state.value().step == "name":
        var data: Dict[String, String] = {"name": text.copy()}
        _ = bot.send_message(
            chat_id, String(t"Тебя зовут {text}? Ответь «да» или «нет».")
        )
        bot.dialogs.set(bot_id, chat_id, user_id, DialogState("confirm", data^))
    elif text.lower() == "да":
        ref name = state.value().data["name"]
        _ = bot.send_message(chat_id, String(t"Рад знакомству, {name}!"))
        bot.dialogs.clear(bot_id, chat_id, user_id)
    elif text.lower() == "нет":
        start_dialog(bot, update)
    else:
        _ = bot.send_message(chat_id, "Ответь «да» или «нет», либо отправь /cancel.")
