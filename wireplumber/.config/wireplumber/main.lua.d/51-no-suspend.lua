-- Never suspend Bluetooth outputs. WirePlumber 0.4 format: 0.5+ ignores this
-- file and reads wireplumber.conf.d/51-no-suspend.conf instead.
rule = {
  matches = {
    {
      { "node.name", "matches", "bluez_output.*" },
    },
  },
  apply_properties = {
    ["session.suspend-timeout-seconds"] = 0,
  },
}

table.insert(bluez_monitor.rules, rule)
