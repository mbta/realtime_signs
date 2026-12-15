defmodule PaMessages.PaMessage do
  defstruct id: nil,
            inserted_at: nil,
            alert_id: nil,
            visual_text: nil,
            audio_text: nil,
            audio_url: nil,
            priority: nil,
            sign_ids: [],
            interval_in_ms: nil

  @type t :: %__MODULE__{
          id: integer(),
          inserted_at: DateTime.t(),
          alert_id: String.t() | nil,
          visual_text: String.t(),
          audio_text: String.t(),
          audio_url: String.t(),
          priority: integer(),
          sign_ids: [String.t()],
          interval_in_ms: non_neg_integer()
        }

  defimpl Content.Audio do
    def to_tts(%PaMessages.PaMessage{visual_text: visual_text} = message) do
      audio =
        case message do
          %{audio_url: nil, audio_text: audio_text} -> audio_text
          %{audio_url: audio_url} -> {:url, audio_url}
        end

      {audio, visual_text}
    end

    def to_logs(%PaMessages.PaMessage{id: id, priority: priority, interval_in_ms: interval_in_ms}) do
      [pa_message_id: id, pa_message_priority: priority, pa_message_interval: interval_in_ms]
    end
  end
end
