-- Ashura: loaded into ashura-play's mpv. mpv-mpris keeps reporting "paused"
-- after mpv moves to the next song; a very short pause and resume when each
-- file starts makes the music bar show "playing" again.
mp.register_event("file-loaded", function()
    if mp.get_property_bool("pause") then return end
    mp.set_property_bool("pause", true)
    mp.add_timeout(0.03, function() mp.set_property_bool("pause", false) end)
end)
