import os

/// Loggers do app, separados por categoria.
/// Para ver: no Xcode (console de depuração) ou no Console.app filtrando por
/// subsistema "com.euzebio.canivete".
enum Log {
    private static let subsystem = "com.euzebio.canivete"

    static let app         = Logger(subsystem: subsystem, category: "app")
    static let eventTap    = Logger(subsystem: subsystem, category: "eventTap")
    static let permissions = Logger(subsystem: subsystem, category: "permissions")
    static let events      = Logger(subsystem: subsystem, category: "events")
    static let modules     = Logger(subsystem: subsystem, category: "modules")
}
