script_name("Furry Trucker")
script_author("Furry Studio")
script_version("1.0.0 BETA")
script_version_number(100)
script_moonloader(026)
script_url("https://github.com/uaonline994-droid/Furry-Trucker")

local App = require "furrytrucker.app"
local sampev = require "samp.events"

function sampev.onShowDialog(dialogId, style, title, button1, button2, text)
    App.onDialog(dialogId, title, text)
end

function sampev.onServerMessage(color, text)
    App.onServerMessage(color, text)
end

function main()
    repeat wait(100) until isSampAvailable()
    App.start()
    while true do
        wait(0)
        App.update()
    end
end
