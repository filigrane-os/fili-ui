// The types a property can have, for the menus and the headers that show them. `yaml` is how the value is written in a
// front matter ("text", "date", "list" or "check"); what the type says more is kept by the application.
import QtQuick

QtObject {
    readonly property var all: [
        { id: "text", label: FiliHost.tr("Text"), icon: "align-left", yaml: "text" },
        { id: "number", label: FiliHost.tr("Number"), icon: "hash", yaml: "text" },
        { id: "select", label: FiliHost.tr("Select"), icon: "circle-down", yaml: "text" },
        { id: "multi", label: FiliHost.tr("Multi-select"), icon: "list", yaml: "list" },
        { id: "status", label: FiliHost.tr("Status"), icon: "loader", yaml: "text" },
        { id: "date", label: FiliHost.tr("Date"), icon: "calendar", yaml: "date" },
        { id: "person", label: FiliHost.tr("Person"), icon: "users", yaml: "list" },
        { id: "files", label: FiliHost.tr("Files"), icon: "paperclip", yaml: "list" },
        { id: "check", label: FiliHost.tr("Checkbox"), icon: "square-check", yaml: "check" },
        { id: "url", label: FiliHost.tr("URL"), icon: "link", yaml: "text" },
        { id: "phone", label: FiliHost.tr("Phone"), icon: "phone", yaml: "text" },
        { id: "email", label: FiliHost.tr("Email"), icon: "at-sign", yaml: "text" }
    ]
    // Without an application to keep it, only what the front matter says by itself
    readonly property var plain: [
        { id: "text", label: FiliHost.tr("Text"), icon: "align-left", yaml: "text" },
        { id: "date", label: FiliHost.tr("Date"), icon: "calendar", yaml: "date" },
        { id: "list", label: FiliHost.tr("List"), icon: "list", yaml: "list" },
        { id: "check", label: FiliHost.tr("Checkbox"), icon: "square-check", yaml: "check" }
    ]
    function of(id) {
        return all.find(t => t.id === id) || plain.find(t => t.id === id) || all[0];
    }
    // The type a value has when none was chosen
    function inferred(yaml) {
        return yaml === "list" ? "multi" : yaml === "date" ? "date" : yaml === "check" ? "check" : "text";
    }
    // The values chosen from a list of options
    function chosen(id) {
        return id === "select" || id === "status" || id === "multi" || id === "person";
    }
}
