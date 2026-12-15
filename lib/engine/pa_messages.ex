defmodule Engine.PaMessages do
  use GenServer
  require Logger

  alias PaMessages.PaMessage

  @type state :: %{
          pa_messages_last_sent: %{non_neg_integer() => DateTime.t()},
          pa_messages_table: :ets.tab()
        }

  @minute_in_ms 1000 * 60

  def start_link([]) do
    GenServer.start_link(__MODULE__, [], name: __MODULE__)
  end

  @callback all_pa_messages() :: [PaMessage.t()]
  def all_pa_messages(table \\ :pa_messages) do
    case :ets.lookup(table, :value) do
      [{:value, data}] -> data
      _ -> []
    end
  end

  @impl true
  def init(_) do
    # Add some delay to wait for sign processes to come up before sending PA messages
    Process.send_after(self(), :update, 10000)
    state = %{pa_messages_last_sent: %{}, pa_messages_table: :pa_messages}
    create_tables(state)
    {:ok, state}
  end

  def create_tables(state) do
    :ets.new(state.pa_messages_table, [:named_table, read_concurrency: true])
  end

  @impl true
  def handle_info(:update, state) do
    schedule_update(self())

    state =
      case get_active_pa_messages() do
        {:ok, pa_messages} ->
          :ets.insert(state.pa_messages_table, {:value, pa_messages})
          play_pa_messages(pa_messages, state)

        {:error, %Req.Response{status: status, body: body}} ->
          Logger.error("pa_messages_response_error: status=#{status} body=#{body}")
          state

        {:error, error} ->
          Logger.error("pa_messages_response_error: error=#{inspect(error)}")
          state
      end

    {:noreply, state}
  end

  @spec play_pa_messages([PaMessages.PaMessage.t()], state()) :: state()
  defp play_pa_messages(pa_messages, state) do
    now = DateTime.utc_now()

    # Choose highest priority message(s) on a per-sign basis. Play all emergency messages,
    # otherwise a single disruption message, or finally all PSAs.
    {play_now, state} =
      for message <- pa_messages, sign_id <- message.sign_ids do
        {sign_id, message}
      end
      |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
      |> Enum.flat_map(fn {sign_id, messages} ->
        Enum.sort_by(messages, &message_sort_key/1)
        |> Enum.chunk_by(fn
          %PaMessage{priority: 1} -> :emergency
          %PaMessage{} = message when message.priority in [3, 4] -> message.id
          %PaMessage{priority: 5} -> :psa
        end)
        |> List.first([])
        |> Enum.map(&{sign_id, &1})
      end)
      |> Enum.group_by(&elem(&1, 1), &elem(&1, 0))
      |> Enum.sort_by(fn {message, _} -> message_sort_key(message) end)
      |> Enum.flat_map_reduce(state, fn {message, sign_ids}, state ->
        last_sent = Map.get(state.pa_messages_last_sent, message.id, DateTime.from_unix!(0))

        if DateTime.diff(DateTime.utc_now(), last_sent, :millisecond) >= message.interval_in_ms do
          {[{message, sign_ids}], put_in(state, [:pa_messages_last_sent, message.id], now)}
        else
          {[], state}
        end
      end)

    Enum.each(play_now, fn {message, sign_ids} ->
      for sign_id <- sign_ids,
          {sign, should_play?} =
            RealtimeSigns.pa_message_engine().play_pa_message(sign_id, message),
          should_play? do
        sign
      end
      |> Enum.group_by(& &1.scu_id)
      |> Enum.map(fn {_, [first | _] = signs} ->
        %{
          first
          | audio_zones: Enum.flat_map(signs, & &1.audio_zones) |> Enum.uniq(),
            id: Enum.map_join(signs, ",", & &1.id)
        }
      end)
      |> Signs.Utilities.Audio.send_audio([message])
    end)

    state
  end

  defp message_sort_key(message), do: {message.priority, -DateTime.to_unix(message.inserted_at)}

  @callback play_pa_message(String.t(), PaMessage.t()) ::
              {Signs.Realtime.t() | Signs.Bus.t(), boolean()}
  def play_pa_message(sign_id, message) do
    GenServer.call(:"Signs/#{sign_id}", {:play_pa_message, message})
  end

  defp get_active_pa_messages() do
    active_pa_messages_url =
      Application.get_env(:realtime_signs, :screenplay_base_url) <>
        Application.get_env(:realtime_signs, :active_pa_messages_path)

    http_client = Application.get_env(:realtime_signs, :http_client)

    case http_client.get(
           active_pa_messages_url,
           headers: [x_api_key: Application.get_env(:realtime_signs, :screenplay_api_key)],
           receive_timeout: 2000
         ) do
      {:ok, %Req.Response{status: 200, body: data}} ->
        pa_messages =
          for %{
                "id" => pa_id,
                "inserted_at" => inserted_at,
                "alert_id" => alert_id,
                "visual_text" => visual_text,
                "audio_text" => audio_text,
                "audio_url" => audio_url,
                "interval_in_minutes" => interval_in_minutes,
                "priority" => priority,
                "sign_ids" => sign_ids
              } <- data do
            {:ok, inserted_at, 0} = DateTime.from_iso8601(inserted_at)

            %PaMessage{
              id: pa_id,
              inserted_at: inserted_at,
              alert_id: alert_id,
              visual_text: visual_text,
              audio_text: audio_text,
              audio_url: audio_url,
              priority: priority,
              sign_ids: sign_ids,
              interval_in_ms: interval_in_minutes * @minute_in_ms
            }
          end

        {:ok, pa_messages}

      {:ok, other} ->
        {:error, other}

      {:error, error} ->
        {:error, error}
    end
  end

  defp schedule_update(pid) do
    Process.send_after(pid, :update, 1_000)
  end
end
