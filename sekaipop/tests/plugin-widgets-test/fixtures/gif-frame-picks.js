.pragma library
// a folder as the source and one picture already chosen when the widget is made (a preset at
// boot): it shows that one, with its own caption, not "Looking in…" and the widget's caption
function settings() {
    var here = Qt.resolvedUrl(".").toString().replace("file://", "")
    return { source: here + "gifs", picks: here + "sample.gif | Picked", caption: "Widget caption", tilt: 0 }
}
