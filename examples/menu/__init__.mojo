from mojogram import Bot, InlineKeyboardButton, InlineKeyboardMarkup, Update


def show_menu(mut bot: Bot, update: Update) raises:
    ref message = update.message.value()
    var row: List[InlineKeyboardButton] = [
        InlineKeyboardButton("Показать статус", "status")
    ]
    var rows: List[List[InlineKeyboardButton]] = [row^]
    _ = bot.send_message(message.chat.id, "Меню", keyboard=InlineKeyboardMarkup(rows^))


def show_status(mut bot: Bot, update: Update) raises:
    ref callback = update.callback_query.value()
    _ = bot.answer_callback_query(callback.id)
    if callback.has_accessible_message():
        ref message = callback.message.value()
        _ = bot.edit_message_text(message.chat.id, message.message_id, "Бот работает")
