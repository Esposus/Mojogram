struct UpdateResponse(Defaultable, Movable):
    var ok: Bool
    var result: List[Update]

    def __init__(out self):
        self.ok = False
        self.result = List[Update]()


struct Update(Copyable, Defaultable, Writable):
    var update_id: Int
    var message: Optional[Message]

    def __init__(out self):
        self.update_id = 0
        self.message = Optional[Message]()

    def write_to(self, mut writer: Some[Writer]):
        writer.write(t"Update(update_id={self.update_id}, message={self.message})")


struct Message(Copyable, Defaultable, Writable):
    var message_id: Int
    var chat: Chat
    var `from`: Optional[User]
    var text: Optional[String]

    def __init__(out self):
        self.message_id = 0
        self.chat = Chat()
        self.`from` = Optional[User]()
        self.text = Optional[String]()

    def write_to(self, mut writer: Some[Writer]):
        writer.write(t"Message(id={self.message_id}, chat_id={self.chat.id}, text={self.text})")


@fieldwise_init
struct User(Copyable, Defaultable):
    var id: Int
    var is_bot: Bool
    var first_name: String
    var last_name: Optional[String]
    var username: Optional[String]
    var language_code: Optional[String]
    var is_premuim: Optional[Bool]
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


struct Chat(Copyable, Defaultable):
    var id: Int
    var type: String
    var title: Optional[String]
    var username: Optional[String]
    var first_name: Optional[String]
    var last_name: Optional[String]
    var is_forum: Optional[Bool]
    var is_direct_message: Optional[Bool]


struct MessageId(Defaultable, Movable):
    var message_id: Int

    def __init__(out self):
        self.message_id = 0


struct ResponseParameters(Movable):
    var retry_after: Int

    def __init__(out self):
        self.retry_after = 0


struct TelegramResponse[T: Defaultable & Deinitable & Movable](Defaultable, Movable):
    var ok: Bool
    var result: Optional[Self.T]
    var error_code: Optional[Int]
    var parameters: Optional[ResponseParameters]

    def __init__(out self):
        self.ok = False
        self.result = Optional[Self.T]()
        self.error_code = Optional[Int]()
        self.parameters = Optional[ResponseParameters]()
