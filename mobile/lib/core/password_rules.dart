/// true si la contraseña trae al menos un carácter especial
/// (cualquier cosa que no sea letra, número o espacio).
/// Es la misma regla que valida el servidor.
bool hasSpecialChar(String value) =>
    RegExp(r'[^\p{L}\p{N}\s]', unicode: true).hasMatch(value);

const passwordSpecialCharMessage =
    'Incluye al menos un carácter especial (por ejemplo ! @ # \$ %)';