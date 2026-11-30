"""Builds bounded, binary-safe multipart requests for local uploads."""

from floki.headers import Headers

from .errors import TelegramError


def _contains(data: Span[Byte, _], needle: Span[Byte, _]) -> Bool:
    for i in range(len(data) - len(needle) + 1):
        if data[i : i + len(needle)] == needle:
            return True
    return False


def _multipart(
    mut headers: Headers,
    chat_id: Int,
    field: String,
    path: String,
    filename: String,
    max_bytes: Int,
) raises TelegramError -> List[Byte]:
    if max_bytes < 1 or max_bytes > 50_000_000 or filename == "":
        raise TelegramError(
            "input", "upload", 0, None, "Invalid upload limit or filename", 0
        )
    for byte in filename.as_bytes():
        if byte < 32 or byte == 34 or byte == 92 or byte == 127:
            raise TelegramError("input", "upload", 0, None, "Invalid filename", 0)

    var file_data: List[Byte]
    try:
        with open(path, "r") as file:
            file_data = file.read_bytes(max_bytes + 1)
    except:
        raise TelegramError("file", "upload", 0, None, "Cannot read upload file", 0)
    if len(file_data) > max_bytes:
        raise TelegramError("input", "upload", 0, None, "File exceeds upload limit", 0)

    var boundary = String("mojogram-boundary-0")
    var suffix = 0
    while _contains(Span(file_data), boundary.as_bytes()):
        suffix += 1
        boundary = String(t"mojogram-boundary-{suffix}")

    var prefix = String(
        t"--{boundary}\r\nContent-Disposition: form-data;"
        t" name=\"chat_id\"\r\n\r\n{chat_id}\r\n"
    )
    prefix += String(
        t"--{boundary}\r\nContent-Disposition: form-data; name=\"{field}\";"
        t" filename=\"{filename}\"\r\n"
    )
    prefix += "Content-Type: application/octet-stream\r\n\r\n"
    var end = String(t"\r\n--{boundary}--\r\n")
    var body = List[Byte](
        capacity=prefix.byte_length() + len(file_data) + end.byte_length()
    )
    body.extend(prefix.as_bytes())
    body.extend(Span(file_data))
    body.extend(end.as_bytes())
    headers = {"Content-Type": String(t"multipart/form-data; boundary={boundary}")}
    return body^


def _safe_file_path(path: String) -> Bool:
    if path == "" or path.startswith("/") or path.endswith("/"):
        return False
    for part in path.split("/"):
        if part == "" or part == "." or part == "..":
            return False
        for byte in part.as_bytes():
            if not (
                (byte >= 48 and byte <= 57)
                or (byte >= 65 and byte <= 90)
                or (byte >= 97 and byte <= 122)
                or byte == 45
                or byte == 46
                or byte == 95
            ):
                return False
    return True
