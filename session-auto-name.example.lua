-- Copy to ~/.config/rex/session-auto-name.lua and edit.
return {
  -- Set to false to stop renaming without stopping the listener.
  enabled = true,

  -- Text put before the directory name, for example "proj-" -> "proj-rex".
  prefix = "",

  -- Maximum length of the final session label.
  max_length = 48,

  -- Leave a label alone once you rename a session yourself.
  keep_manual = true,

  -- Only track new sessions whose label is a server-generated codename.
  -- Sessions created with an explicit label are left alone. Set to false to
  -- track every new session.
  only_generated = true,

  -- Wait this long after the last directory change before renaming.
  debounce_ms = 300,

  -- Lua patterns of directory names to ignore.
  ignore = { "^tmp$", "^private$" },

  -- Print each rename and decision to the log.
  debug = false,
}
