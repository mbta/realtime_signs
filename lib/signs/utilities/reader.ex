defmodule Signs.Utilities.Reader do
  @spec read_sign(Signs.Realtime.t(), [[Message.t()]]) :: Signs.Realtime.t()
  def read_sign(%{tick_read: 0} = sign, messages) do
    multiple? = List.flatten(messages) |> length() > 1

    audios =
      Enum.flat_map(messages, fn list ->
        Enum.flat_map(list, &Message.to_audio(&1, multiple?))
      end) ++ delay_announcements(sign)

    if audios != [] do
      Signs.Utilities.Audio.send_audio([sign], audios)
    end

    %{sign | tick_read: sign.read_period_seconds}
  end

  def read_sign(sign, _) do
    sign
  end

  defp delay_announcements(sign) do
    sources = Enum.flat_map(sign.configs, & &1.sources)

    overridden_alert_ids =
      RealtimeSigns.pa_message_engine().all_pa_messages()
      |> Enum.map(& &1.alert_id)
      |> Enum.reject(&is_nil/1)
      |> MapSet.new()

    RealtimeSigns.alert_engine().all_alerts()
    |> Enum.filter(fn alert ->
      alert.effect == "DELAY" and alert.id not in overridden_alert_ids and
        Enum.any?(alert.informed_entities, fn ie ->
          Enum.any?(sources, fn source ->
            (!ie.route_id or ie.route_id == source.route_id) and
              (!ie.stop_id or ie.stop_id == source.stop_id) and
              (!ie.direction_id or ie.direction_id == source.direction_id)
          end)
        end)
    end)
    |> Enum.sort_by(& &1.updated_at, {:desc, DateTime})
    |> Enum.take(1)
    |> Enum.map(&%Content.Audio.Delay{alert: &1})
  end

  @spec do_announcements(Signs.Realtime.t(), [[Message.t()]]) :: Signs.Realtime.t()
  def do_announcements(sign, messages) do
    {audios, sign} = Signs.Utilities.Audio.get_announcements(sign, messages)

    if audios != [] do
      Signs.Utilities.Audio.send_audio([sign], audios)
      update_in(sign.tick_read, &if(&1 < 120, do: &1 + sign.read_period_seconds, else: &1))
    else
      sign
    end
  end
end
