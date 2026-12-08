defmodule Content.Audio.Delay do
  @enforce_keys [:alert]
  defstruct @enforce_keys

  defimpl Content.Audio do
    def to_tts(%Content.Audio.Delay{alert: alert}) do
      cause = PaEss.Utilities.alert_cause_text(alert.cause)
      time = if(s = PaEss.Utilities.alert_severity_text(alert.severity), do: " of #{s}", else: "")
      text = "Trains are experiencing delays#{time} due to #{cause}."
      {text, text}
    end

    def to_logs(%Content.Audio.Delay{}) do
      []
    end
  end
end
