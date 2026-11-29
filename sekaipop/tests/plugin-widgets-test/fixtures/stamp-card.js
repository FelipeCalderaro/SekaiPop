.pragma library
function settings() {
    var d = new Date(), p = function (n) { return (n < 10 ? "0" : "") + n }
    function day(k) { var x = new Date(d.getFullYear(), d.getMonth(), d.getDate() + k); return x.getFullYear() + "-" + p(x.getMonth() + 1) + "-" + p(x.getDate()) }
    return { stamps: [day(-11), day(-10), day(-9), day(-8), day(-7), day(-6), day(-5), day(-3), day(-2), day(-1)].join(",") }
}
