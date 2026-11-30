struct UpdateResponse(Defaultable, Movable):
    var ok: Bool
    var result: List[Update]

    def __init__(out self):
        self.ok = False
        self.result = List[Update]()


struct Update(Copyable, Defaultable, Writable):
    var update_id: Int
    var message: Optional[Message]
    var callback_query: Optional[CallbackQuery]

    def __init__(out self):
        self.update_id = 0
        self.message = Optional[Message]()
        self.callback_query = None

    def write_to(self, mut writer: Some[Writer]):
        writer.write(t"Update(update_id={self.update_id}, message={self.message})")


struct Message(Copyable, Defaultable, Writable):
    var message_id: Int
    var date: Optional[Int]
    var chat: Chat
    var `from`: Optional[User]
    var text: Optional[String]
    var reply_to_message: Optional[RepliedMessage]
    var caption: Optional[String]
    var photo: Optional[List[PhotoSize]]
    var document: Optional[Document]

    def __init__(out self):
        self.message_id = 0
        self.date = None
        self.chat = Chat()
        self.`from` = Optional[User]()
        self.text = None
        self.reply_to_message = None
        self.caption = None
        self.photo = None
        self.document = None

    def write_to(self, mut writer: Some[Writer]):
        writer.write(
            t"Message(id={self.message_id}, chat_id={self.chat.id}, text={self.text})"
        )


@fieldwise_init
struct User(Copyable, Defaultable):
    var id: Int
    var is_bot: Bool
    var first_name: String
    var last_name: Optional[String]
    var username: Optional[String]
    var language_code: Optional[String]
    var is_premium: Optional[Bool]
    var added_to_attachment_menu: Optional[Bool]
    var can_join_groups: Optional[Bool]
    var can_read_all_group_messages: Optional[Bool]
    var supports_guest_queries: Optional[Bool]
    var supports_inline_queries: Optional[Bool]
    var can_connect_to_business: Optional[Bool]
    var has_main_web_app: Optional[Bool]
    var has_topics_enabled: Optional[Bool]
    var allows_users_to_create_topics: Optional[Bool]
    var can_manage_bots: Optional[Bool]
    var supports_join_request_queries: Optional[Bool]


@fieldwise_init
struct BotFullInfo(Copyable, Defaultable):
    """Represents the bot identity and capabilities returned by getMe."""

    var id: Int
    var is_bot: Bool
    var first_name: String
    var username: Optional[String]
    var active_usernames: Optional[List[String]]
    var can_join_groups: Optional[Bool]
    var can_read_all_group_messages: Optional[Bool]
    var supports_guest_queries: Optional[Bool]
    var supports_inline_queries: Optional[Bool]
    var inline_query_placeholder: Optional[String]
    var needs_inline_query_location: Optional[Bool]
    var can_connect_to_business: Optional[Bool]
    var has_main_web_app: Optional[Bool]
    var has_topics_enabled: Optional[Bool]
    var allows_users_to_create_topics: Optional[Bool]
    var has_topic_sidebar: Optional[Bool]
    var can_manage_bots: Optional[Bool]
    var supports_join_request_queries: Optional[Bool]


struct Chat(Copyable, Defaultable):
    var id: Int
    var type: String
    var title: Optional[String]
    var username: Optional[String]
    var first_name: Optional[String]
    var last_name: Optional[String]
    var is_forum: Optional[Bool]
    var is_direct_message: Optional[Bool]
    var is_direct_messages: Optional[Bool]


struct MessageId(Copyable, Defaultable):
    var message_id: Int

    def __init__(out self):
        self.message_id = 0


struct ResponseParameters(Movable):
    var retry_after: Optional[Int]
    var migrate_to_chat_id: Optional[Int]

    def __init__(out self):
        self.retry_after = None
        self.migrate_to_chat_id = None


struct TelegramResponse[T: Defaultable & Deinitable & Movable](Defaultable, Movable):
    var ok: Bool
    var result: Optional[Self.T]
    var error_code: Optional[Int]
    var description: Optional[String]
    var parameters: Optional[ResponseParameters]

    def __init__(out self):
        self.ok = False
        self.result = Optional[Self.T]()
        self.error_code = Optional[Int]()
        self.description = Optional[String]()
        self.parameters = Optional[ResponseParameters]()


@fieldwise_init
struct CallbackQuery(Copyable, Defaultable):
    var id: String
    var `from`: User
    var message: Optional[Message]
    var inline_message_id: Optional[String]
    var chat_instance: String
    var data: Optional[String]
    var game_short_name: Optional[String]

    def has_accessible_message(self) -> Bool:
        """Checks whether this callback refers to an accessible chat message."""
        return self.message and self.message.value().date.or_else(-1) != 0


@fieldwise_init
struct InlineKeyboardButton(Copyable):
    var text: String
    var callback_data: String


@fieldwise_init
struct InlineKeyboardMarkup(Copyable):
    var inline_keyboard: List[List[InlineKeyboardButton]]


@fieldwise_init
struct RepliedMessage(Copyable, Defaultable):
    """Represents the immediate reply target without recursive nesting."""

    var message_id: Int
    var chat: Chat
    var text: Optional[String]


@fieldwise_init
struct PhotoSize(Copyable, Defaultable):
    var file_id: String
    var file_unique_id: String
    var width: Int
    var height: Int
    var file_size: Optional[Int]


@fieldwise_init
struct Document(Copyable, Defaultable):
    var file_id: String
    var file_unique_id: String
    var file_name: Optional[String]
    var mime_type: Optional[String]
    var file_size: Optional[Int]


@fieldwise_init
struct TelegramFile(Copyable, Defaultable):
    var file_id: String
    var file_unique_id: String
    var file_size: Optional[Int]
    var file_path: Optional[String]
