hs.alert.show("Keybindings loaded")

local function bindAppToggle(key, bundleId, launchName)
  hs.hotkey.bind({ "alt" }, key, function()
    local app = hs.application.get(bundleId)
    if app then
      if app:isFrontmost() then
        app:hide()
      else
        app:activate()
      end
    elseif launchName then
      hs.application.launchOrFocus(launchName)
    else
      hs.application.launchOrFocusByBundleID(bundleId)
    end
  end)
end

bindAppToggle("W", "com.mitchellh.ghostty")
-- Alt+C toggles Vivaldi when running and opens Chrome otherwise.
bindAppToggle("C", "com.vivaldi.Vivaldi", "Chrome")
bindAppToggle("S", "com.tinyspeck.slackmacgap")
bindAppToggle("D", "com.hnc.Discord")
bindAppToggle("Z", "com.spotify.client")
bindAppToggle("X", "com.google.Chrome.app.kjgfgldnnfoeklkmfkjfagphfepbbdan", "Google Meet")
bindAppToggle("e", "org.alacritty")
bindAppToggle("q", "com.superlogical.rex")
bindAppToggle("t", "com.openai.codex")
