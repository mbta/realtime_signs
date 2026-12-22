defmodule Signs.RealtimeTest do
  use ExUnit.Case, async: false
  import ExUnit.CaptureLog
  import Mox

  @headway_config %Engine.Config.Headway{headway_id: "id", range_low: 11, range_high: 13}

  @src %Signs.Config.Source{
    stop_id: "1",
    direction_id: 0,
    route_id: "Red"
  }

  @src_2 %Signs.Config.Source{
    stop_id: "2",
    direction_id: 0,
    route_id: "Red"
  }

  @fake_time DateTime.new!(~D[2023-01-01], ~T[12:00:00], "America/New_York")
  def fake_time_fn, do: @fake_time

  @midnight_time DateTime.new!(~D[2023-01-01], ~T[00:00:00], "America/New_York")
  def fake_midnight_fn, do: @midnight_time

  @sign %Signs.Realtime{
    id: "sign_id",
    pa_ess_loc: "TEST",
    scu_id: "TESTSCU001",
    text_zone: "TEST-x",
    audio_zones: ["TEST-x"],
    configs: [
      %Signs.Config{
        terminal?: false,
        sources: [@src],
        headway_group: "headway_group",
        headway_destination: :southbound,
        destination: :southbound,
        announce_arriving?: true,
        announce_boarding?: false
      }
    ],
    current_content: [{"Southbound trains", "Every 11 to 13 min", 6}],
    current_time_fn: &Signs.RealtimeTest.fake_time_fn/0,
    last_update: @fake_time,
    tick_read: 1,
    read_period_seconds: 100,
    pa_message_plays: %{},
    last_message_log_time: @fake_time
  }

  @mezzanine_sign %{
    @sign
    | configs: [
        %Signs.Config{
          sources: [@src],
          headway_group: "group",
          headway_destination: :northbound,
          destination: :northbound,
          terminal?: false,
          announce_arriving?: false,
          announce_boarding?: false
        },
        %Signs.Config{
          sources: [@src_2],
          headway_group: "group",
          headway_destination: :southbound,
          destination: :southbound,
          terminal?: false,
          announce_arriving?: false,
          announce_boarding?: false
        }
      ],
      current_content: [{"Red line trains", "Every 11 to 13 min", 6}]
  }

  @multi_route_mezzanine_sign %{
    @sign
    | configs: [
        %Signs.Config{
          sources: [%{@src | route_id: "Orange"}],
          headway_group: "group",
          headway_destination: :northbound,
          destination: :northbound,
          terminal?: false,
          announce_arriving?: false,
          announce_boarding?: false
        },
        %Signs.Config{
          sources: [@src_2],
          headway_group: "group",
          headway_destination: :southbound,
          destination: :southbound,
          terminal?: false,
          announce_arriving?: true,
          announce_boarding?: false
        }
      ],
      current_content: [{"Trains", "Every 11 to 13 min", 6}]
  }

  @jfk_mezzanine_sign %{
    @sign
    | pa_ess_loc: "RJFK",
      text_zone: "RJFK-m",
      configs: [
        %Signs.Config{
          sources: [@src],
          headway_group: "group",
          headway_destination: :southbound,
          destination: :southbound,
          terminal?: false,
          announce_arriving?: false,
          announce_boarding?: false
        },
        %Signs.Config{
          sources: [%{@src | stop_id: "70086", direction_id: 1}],
          headway_group: "group",
          headway_destination: "place-alfcl",
          destination: "place-alfcl",
          terminal?: false,
          announce_arriving?: false,
          announce_boarding?: false
        }
      ]
  }

  @terminal_sign %{
    @sign
    | configs: [
        %{
          Enum.at(@sign.configs, 0)
          | terminal?: true,
            announce_arriving?: false,
            announce_boarding?: true
        }
      ]
  }

  @alewife_sign %{
    @terminal_sign
    | configs: [
        %{
          Enum.at(@sign.configs, 0)
          | terminal?: true,
            sources: [%{@src | stop_id: "70061"}],
            announce_arriving?: false,
            announce_boarding?: true
        }
      ]
  }

  @ashmont_sign %{
    @sign
    | configs: [
        %Signs.Config{
          headway_group: "group",
          headway_destination: "place-alfcl",
          destination: "place-alfcl",
          terminal?: true,
          sources: [
            %Signs.Config.Source{
              stop_id: "70094",
              direction_id: 1,
              route_id: "Red"
            }
          ],
          announce_arriving?: false,
          announce_boarding?: true
        }
      ]
  }

  @park_st_sign %{
    @sign
    | configs: [
        %{
          Enum.at(@sign.configs, 0)
          | sources: [%{@src | stop_id: "70198"}],
            announce_arriving?: false,
            announce_boarding?: true
        }
      ]
  }

  @gl_config %Signs.Config{
    headway_group: "green_trunk",
    headway_destination: :eastbound,
    destination: :eastbound,
    terminal?: false,
    sources: [],
    announce_arriving?: true,
    announce_boarding?: false
  }

  @gl_trunk_sign %{
    @sign
    | configs: [
        %{@gl_config | destination: "place-gover", sources: [%{@src | route_id: "Green-B"}]},
        %{@gl_config | destination: "place-gover", sources: [%{@src | route_id: "Green-C"}]},
        %{@gl_config | destination: "place-unsqu", sources: [%{@src | route_id: "Green-D"}]},
        %{@gl_config | destination: "place-mdftf", sources: [%{@src | route_id: "Green-E"}]}
      ]
  }

  setup :verify_on_exit!

  setup do
    stub(Engine.StationStops.Mock, :get_parent_stop, fn
      "alewife" -> "place-alfcl"
      "ashmont" -> "place-asmnl"
      "shawmut" -> "place-smmnl"
      "braintree" -> "place-brntn"
      "mattapan" -> "place-matt"
      "park_st" -> "place-pktrm"
      "boston_college" -> "place-lake"
      "cleveland_circle" -> "place-clmnl"
      "government_center" -> "place-gover"
      "union_square" -> "place-unsqu"
      "riverside" -> "place-river"
      "medford_tufts" -> "place-mdftf"
      "wonderland" -> "place-wondl"
      "forest_hills" -> "place-forhl"
    end)

    :ok
  end

  describe "run loop" do
    setup do
      stub(Engine.Config.Mock, :sign_config, fn _, _ -> :auto end)
      stub(Engine.Config.Mock, :headway_config, fn _, _ -> @headway_config end)
      stub(Engine.Alerts.Mock, :min_stop_status, fn _ -> :none end)
      stub(Engine.Alerts.Mock, :all_alerts, fn -> [] end)
      stub(Engine.Predictions.Mock, :for_stop, fn _, _, _ -> [] end)
      stub(Engine.ScheduledHeadways.Mock, :display_headways?, fn _, _, _ -> true end)
      stub(Engine.ScheduledHeadways.Mock, :get_last_scheduled_departure, fn _ -> nil end)
      stub(Engine.Locations.Mock, :for_vehicle, fn _ -> nil end)
      stub(Engine.LastTrip.Mock, :is_last_trip?, fn _ -> false end)
      stub(Engine.LastTrip.Mock, :get_recent_departures, fn _ -> %{} end)
      stub(Engine.PaMessages.Mock, :all_pa_messages, fn -> [] end)

      stub(Engine.ScheduledHeadways.Mock, :get_first_scheduled_departure, fn _ ->
        datetime(~T[05:00:00])
      end)

      stub(Engine.ScheduledHeadways.Mock, :get_last_scheduled_departure, fn _ ->
        datetime(~D[2023-01-02], ~T[02:00:00])
      end)

      :ok
    end

    test "starts up and logs unknown messages" do
      assert {:ok, pid} = GenServer.start_link(Signs.Realtime, @sign)

      log =
        capture_log([level: :warning], fn ->
          send(pid, :foo)
          Process.sleep(50)
        end)

      assert Process.alive?(pid)
      assert log =~ "unknown_message"
    end

    test "decrements ticks and doesn't send audio or text when sign is not expired" do
      assert {:noreply, sign} = Signs.Realtime.handle_info(:run_loop, @sign)
      assert sign.tick_read == 0
    end

    test "refreshes content when expired" do
      expect_messages({"Southbound trains", "Every 11 to 13 min"})
      sign = %{@sign | last_update: Timex.shift(@fake_time, seconds: -200)}
      Signs.Realtime.handle_info(:run_loop, sign)
    end

    test "announces train passing through station" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(destination: :riverside, passthrough: 30, trip_id: "123"),
          prediction(destination: :riverside, passthrough: 30, trip_id: "124")
        ]
      end)

      expect_audios([
        {"The next, Southbound, train; does not take passengers. Please stand back from the platform edge.",
         "The next Southbound train does not take passengers. Please stand back from the platform edge."}
      ])

      assert {:noreply, sign} = Signs.Realtime.handle_info(:run_loop, @sign)
      assert sign.announced_passthroughs == ["123"]
    end

    test "announces train passing through station on short sign" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(destination: :riverside, passthrough: 30, trip_id: "123"),
          prediction(destination: :riverside, passthrough: 30, trip_id: "124")
        ]
      end)

      expect_audios([
        {"The next, Southbound, train; does not take passengers. Please stand back from the platform edge.",
         "The next Southbound train does not take passengers. Please stand back from the platform edge."}
      ])

      assert {:noreply, sign} =
               Signs.Realtime.handle_info(:run_loop, %{@sign | scu_id: "SCOUSCU001"})

      assert sign.announced_passthroughs == ["123"]
    end

    test "does not announce train passing through when arrival is above threshold" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :riverside, passthrough: 31, trip_id: "123")]
      end)

      assert {:noreply, sign} = Signs.Realtime.handle_info(:run_loop, @sign)
      assert sign.announced_passthroughs == []
    end

    test "does not announce passthrough trains for mezzanine signs" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :braintree, passthrough: 30, trip_id: "123")]
      end)

      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :alewife, passthrough: 30, trip_id: "124")]
      end)

      Signs.Realtime.handle_info(:run_loop, @mezzanine_sign)
    end

    test "announces passthrough audio for 'Southbound' headsign" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :southbound, passthrough: 30)]
      end)

      expect_audios([
        {"The next, Southbound, train; does not take passengers. Please stand back from the platform edge.",
         "The next Southbound train does not take passengers. Please stand back from the platform edge."}
      ])

      Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "when custom text is present, display it, overriding alerts" do
      expect(Engine.Config.Mock, :sign_config, fn _, _ ->
        {:static_text, {"custom", "message", "custom message"}}
      end)

      expect(Engine.Alerts.Mock, :min_stop_status, fn _ -> :suspension_closed_station end)
      expect_messages({"custom", "message"})
      expect_audios([{"custom message", nil}])

      assert {_, %{announced_custom_text: "custom message"}} =
               Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "when sign is disabled, it's empty" do
      expect(Engine.Config.Mock, :sign_config, fn _, _ -> :off end)
      expect_messages({"", ""})
      Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "when sign has a default mode, uses that when the sign has no mode configured" do
      expect(Engine.Config.Mock, :sign_config, fn _, default -> default end)
      sign = %{@sign | default_mode: {:static_text, {"default", "message", "default message"}}}

      expect_messages({"default", "message"})
      expect_audios([{"default message", nil}])
      Signs.Realtime.handle_info(:run_loop, sign)
    end

    test "when sign is at a transfer station from a shuttle, and there are no predictions it's empty" do
      expect(Engine.Alerts.Mock, :min_stop_status, fn _ -> :shuttles_transfer_station end)
      expect_messages({"", ""})
      Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "when sign is at a transfer station from a suspension, and there are no predictions it's empty" do
      expect(Engine.Alerts.Mock, :min_stop_status, fn _ -> :suspension_transfer_station end)
      expect_messages({"", ""})
      Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "when sign is at a station closed by shuttles and there are no predictions, it says so" do
      expect(Engine.Alerts.Mock, :min_stop_status, fn _ -> :shuttles_closed_station end)
      expect_messages({"No Southbound svc", "Use shuttle bus"})
      expect_audios([{"No Southbound service. Use shuttle.", nil}])
      Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "when sign is at a station closed and there are no predictions, but shuttles do not run at this station" do
      expect(Engine.Alerts.Mock, :min_stop_status, fn _ -> :shuttles_closed_station end)
      expect_messages({"No Southbound svc", ""})
      expect_audios([{"No Southbound service.", nil}])
      Signs.Realtime.handle_info(:run_loop, %{@sign | uses_shuttles: false})
    end

    test "when sign is at a station closed due to suspension and there are no predictions, it says so" do
      expect(Engine.Alerts.Mock, :min_stop_status, fn _ -> :suspension_closed_station end)
      expect_messages({"No Southbound svc", ""})
      expect_audios([{"No Southbound service.", nil}])
      Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "when sign is at a closed station and there are no predictions, it says so" do
      expect(Engine.Alerts.Mock, :min_stop_status, fn _ -> :station_closure end)
      expect_messages({"No Southbound svc", ""})
      expect_audios([{"No Southbound service.", nil}])
      assert {_, %{announced_alert: true}} = Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "mezzanine sign with alert" do
      expect(Engine.Alerts.Mock, :min_stop_status, fn _ -> :station_closure end)
      expect(Engine.Alerts.Mock, :min_stop_status, fn _ -> :station_closure end)
      expect_messages({"No Red Line", ""})
      expect_audios([{"There is no Red Line service at this station.", nil}])
      Signs.Realtime.handle_info(:run_loop, @mezzanine_sign)
    end

    test "multi-route mezzanine sign with alert" do
      expect(Engine.Alerts.Mock, :min_stop_status, fn _ -> :station_closure end)
      expect(Engine.Alerts.Mock, :min_stop_status, fn _ -> :station_closure end)
      expect_messages({"No train service", ""})
      expect_audios([{"There is no train service at this station.", nil}])
      Signs.Realtime.handle_info(:run_loop, @multi_route_mezzanine_sign)
    end

    test "predictions take precedence over alerts" do
      expect(Engine.Alerts.Mock, :min_stop_status, fn _ -> :suspension_closed_station end)

      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :ashmont, arrival: 120)]
      end)

      expect_messages({"Ashmont      2 min", ""})
      Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "when there are predictions, puts predictions on the sign" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(destination: :ashmont, arrival: 120),
          prediction(destination: :ashmont, arrival: 240),
          prediction(destination: :ashmont, arrival: 360)
        ]
      end)

      expect_messages({"Ashmont      2 min", "Ashmont      4 min"})
      Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "ignores predictions with no departure time or skipped schedule_relationship" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(destination: :alewife, seconds_until_departure: nil),
          prediction(destination: :alewife, arrival: 90, schedule_relationship: :skipped)
        ]
      end)

      Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "when there are no predictions and only one source config, puts headways on the sign" do
      expect(Engine.Config.Mock, :headway_config, fn _, _ ->
        %{@headway_config | range_high: 14}
      end)

      expect_messages({"Southbound trains", "Every 11 to 14 min"})
      Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "generates empty messages if no headway is configured for some reason" do
      expect(Engine.Config.Mock, :headway_config, fn _, _ -> nil end)
      expect_messages({"", ""})
      Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "generates empty messages if outside of service hours" do
      expect(Engine.ScheduledHeadways.Mock, :display_headways?, fn _, _, _ -> false end)
      expect_messages({"", ""})
      Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "generates non-directional headway message at center/mezz signs" do
      expect(Engine.Config.Mock, :headway_config, 2, fn _, _ ->
        %{@headway_config | range_high: 14}
      end)

      expect_messages({"Red line trains", "Every 11 to 14 min"})
      Signs.Realtime.handle_info(:run_loop, @mezzanine_sign)
    end

    test "multi-route mezzanine, same headways" do
      expect(Engine.Config.Mock, :headway_config, 2, fn _, _ ->
        %{@headway_config | range_high: 14}
      end)

      expect_messages({"Trains", "Every 11 to 14 min"})
      Signs.Realtime.handle_info(:run_loop, @multi_route_mezzanine_sign)
    end

    test "when given two source lists, returns earliest result from each" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :ashmont, arrival: 130)]
      end)

      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(destination: :alewife, arrival: 10),
          prediction(destination: :alewife, arrival: 70)
        ]
      end)

      expect_messages({"Ashmont      2 min", "Alewife        ARR"})
      Signs.Realtime.handle_info(:run_loop, @mezzanine_sign)
    end

    test "sorts by arrival or departure depending on which is present" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(destination: :alewife, arrival: 240),
          prediction(destination: :alewife, seconds_until_departure: 480)
        ]
      end)

      expect_messages({"Alewife      4 min", "Alewife      8 min"})
      Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "When the train is stopped a long time away, but not quite max time, shows stopped" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :mattapan, arrival: 1100, stopped: 8, trip_id: "1")]
      end)

      expect_messages({"Mattapan", "Stopped 8 stops away"})
      expect_audios([{"The next, Mattapan, train; is stopped, 8, stops away.", nil}])
      assert {_, %{announced_stalls: [{"1", 8}]}} = Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "second prediction stopped" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(destination: :alewife, arrival: 300),
          prediction(destination: :alewife, arrival: 500, stopped: 2)
        ]
      end)

      expect_messages({"Alewife      5 min", "Alewife     2 stops away"})
      Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "When the train is stopped a long time away from a terminal, shows max time instead of stopped" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(
            destination: :mattapan,
            seconds_until_departure: 2020,
            stopped: 8,
            type: :reverse
          )
        ]
      end)

      expect_messages({"Mattapan   30+ min", ""})
      Signs.Realtime.handle_info(:run_loop, @terminal_sign)
    end

    test "When the train is stopped at the terminal and departing in <= 60 seconds, shows BRD" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(
            destination: :mattapan,
            stopped: 0,
            seconds_until_arrival: -1,
            seconds_until_departure: 60,
            trip_id: "3"
          )
        ]
      end)

      expect_messages({"Mattapan       BRD", ""})
      expect_audios([{"The next, Mattapan, train; is now boarding.", nil}])
      Signs.Realtime.handle_info(:run_loop, @terminal_sign)
    end

    test "When the train is stopped at the terminal and departing in more than 60 seconds, shows mins to departure" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(
            destination: :mattapan,
            stopped: 0,
            seconds_until_arrival: nil,
            seconds_until_departure: 91,
            trip_id: "3"
          )
        ]
      end)

      expect_messages({"Mattapan     2 min", ""})
      Signs.Realtime.handle_info(:run_loop, @terminal_sign)
    end

    test "When the train is stopped a long time away, shows max time instead of stopped" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :mattapan, arrival: 3700, stopped: 8)]
      end)

      expect_messages({"Mattapan   60+ min", ""})
      Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "only the first prediction in a source list can be BRD" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(destination: :mattapan, arrival: 0, stopped: 0, trip_id: "1"),
          prediction(destination: :mattapan, arrival: 100)
        ]
      end)

      expect_messages({"Mattapan       BRD", "Mattapan     2 min"})
      expect_audios([{"The next, Mattapan, train; is now boarding.", nil}])
      assert {_, %{announced_boardings: ["1"]}} = Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "Sorts boarding status to the top" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(destination: :boston_college, arrival: 200),
          prediction(destination: :cleveland_circle, arrival: 250, stopped: 0)
        ]
      end)

      expect_messages({"C-Clvld Cir    BRD", "B-BostonCol  3 min"})
      expect_audios([{"The next, C, train to, Cleveland Circle; is now boarding.", nil}])
      Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "allows ARR on second line" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(destination: :cleveland_circle, arrival: 15, stop_id: "1"),
          prediction(destination: :riverside, arrival: 16, stop_id: "1")
        ]
      end)

      expect_messages({"C-Clvld Cir    ARR", "D-Riverside    ARR"})

      expect_audios([
        {"Attention passengers: The next, C, train to, Cleveland Circle; is now approaching. Please stand back from the platform edge.",
         "C train to Clvlnd Cir is now approaching. Please stand back from the platform edge."}
      ])

      Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "doesn't sort 0 stops away to first for terminals when another departure is sooner" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(destination: :boston_college, seconds_until_departure: 250),
          prediction(destination: :cleveland_circle, seconds_until_departure: 300, stops_away: 0)
        ]
      end)

      expect_messages({"B-BostonCol  4 min", "C-Clvld Cir  5 min"})
      Signs.Realtime.handle_info(:run_loop, @terminal_sign)
    end

    test "Correctly orders BRD predictions between trains mid-trip and those starting their trip" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(
            destination: :riverside,
            stopped: 0,
            seconds_until_arrival: -30,
            seconds_until_departure: 60,
            trip_id: "1"
          ),
          prediction(
            destination: :riverside,
            stopped: 0,
            seconds_until_arrival: -15,
            seconds_until_departure: 75,
            trip_id: "2"
          ),
          prediction(
            destination: :boston_college,
            stopped: 0,
            seconds_until_arrival: nil,
            seconds_until_departure: 60,
            trip_id: "3"
          )
        ]
      end)

      expect_messages({"D-Riverside    BRD", "B-BostonCol    BRD"})

      expect_audios([
        {"The next, D, train to, Riverside; is now boarding.", nil},
        {"The next, B, train to, Boston College; is now boarding.", nil}
      ])

      Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "prefers showing distinct destinations when present" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(destination: :ashmont, arrival: 120),
          prediction(destination: :ashmont, arrival: 500),
          prediction(destination: :braintree, arrival: 700)
        ]
      end)

      expect_messages({"Ashmont      2 min", "Braintree   12 min"})
      Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "does not promote non-canonical destinations" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(destination: :ashmont, arrival: 120),
          prediction(destination: :ashmont, arrival: 500),
          prediction(destination: :shawmut, arrival: 700)
        ]
      end)

      expect_messages({"Ashmont      2 min", "Ashmont      8 min"})
      Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "reads special boarding button announcement at Bowdoin" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(arrival: 0, destination: :wonderland, stopped: 0)]
      end)

      expect_audios([
        {"The next, Wonderland, train; is now boarding.", nil},
        {"Attention Passengers: To board the next train, please push the button on either side of the door.",
         "Attention Passengers: To board the next train, please push the button on either side of the door."}
      ])

      expect_messages({"Wonderland     BRD", ""})

      Signs.Realtime.handle_info(:run_loop, %{
        @sign
        | pa_ess_loc: "BBOW",
          text_zone: "BBOW-e",
          configs: [%{Enum.at(@sign.configs, 0) | sources: [%{@src | direction_id: 1}]}]
      })
    end

    test "Park St track change announcement" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(
            seconds_until_departure: 15,
            stop_id: "70198",
            route_id: "Green-B",
            destination: :boston_college,
            stopped: 0
          )
        ]
      end)

      expect_messages({"B-BostonCol    BRD", ""})

      expect_audios([
        {"Track change: The next, B, train to, Boston College; is now boarding; on the, D, platform.",
         "Track change: The next B train to Boston Coll is now boarding on the D platform."}
      ])

      Signs.Realtime.handle_info(:run_loop, @park_st_sign)
    end

    test "announces approaching" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :ashmont, arrival: 45, trip_id: "1")]
      end)

      expect_messages({"Ashmont      1 min", ""})

      expect_audios([
        {"Attention passengers: The next, Ashmont, train; is now approaching. Please stand back from the platform edge.",
         "Ashmont train is now approaching. Please stand back from the platform edge."}
      ])

      assert {_, %{announced_approachings: ["1"]}} = Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "announces approaching on short signs" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :ashmont, arrival: 45, trip_id: "1")]
      end)

      expect_messages({"Ashmont      1 min", ""})

      expect_audios([
        {"Attention passengers: The next, Ashmont, train; is now approaching. Please stand back from the platform edge.",
         "Ashmont train is now approaching. Please stand back from the platform edge."}
      ])

      assert {_, %{announced_approachings: ["1"]}} =
               Signs.Realtime.handle_info(:run_loop, %{@sign | scu_id: "SCOUSCU001"})
    end

    test "doesn't announce approaching if already announced previously" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :alewife, arrival: 45, trip_id: "1")]
      end)

      expect_messages({"Alewife      1 min", ""})
      Signs.Realtime.handle_info(:run_loop, %{@sign | announced_approachings: ["1"]})
    end

    test "announces approaching for Green Line" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :cleveland_circle, arrival: 30)]
      end)

      expect_messages({"C-Clvld Cir    ARR", ""})

      expect_audios([
        {"Attention passengers: The next, C, train to, Cleveland Circle; is now approaching. Please stand back from the platform edge.",
         "C train to Clvlnd Cir is now approaching. Please stand back from the platform edge."}
      ])

      Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "does not announce approaching for Green Line when >30 secs away" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :cleveland_circle, arrival: 31)]
      end)

      expect_messages({"C-Clvld Cir  1 min", ""})

      Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "announces next prediction if we weren't showing any before" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(destination: :ashmont, arrival: 120),
          prediction(destination: :ashmont, arrival: 240)
        ]
      end)

      expect_messages({"Ashmont      2 min", "Ashmont      4 min"})
      expect_audios([{"The next, Ashmont, train; arrives in, 2, minutes.", nil}])
      Signs.Realtime.handle_info(:run_loop, %{@sign | prev_prediction_keys: []})
    end

    test "doesn't announce ordinary predictions if we had some last time" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :ashmont, arrival: 120)]
      end)

      expect_messages({"Ashmont      2 min", ""})
      Signs.Realtime.handle_info(:run_loop, %{@sign | prev_prediction_keys: [{"Red", 0}]})
    end

    test "announcements delay upcoming readouts" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :ashmont, arrival: 45, trip_id: "1")]
      end)

      expect_messages({"Ashmont      1 min", ""})

      expect_audios([
        {"Attention passengers: The next, Ashmont, train; is now approaching. Please stand back from the platform edge.",
         "Ashmont train is now approaching. Please stand back from the platform edge."}
      ])

      assert {_, %{tick_read: 119}} =
               Signs.Realtime.handle_info(:run_loop, %{@sign | tick_read: 20})
    end

    test "reads predictions" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(destination: :ashmont, arrival: 120),
          prediction(destination: :ashmont, arrival: 240)
        ]
      end)

      expect_messages({"Ashmont      2 min", "Ashmont      4 min"})

      expect_audios([
        {"The next, Ashmont, train; arrives in, 2, minutes.", nil},
        {"The following, Ashmont, train; arrives in, 4, minutes.", nil}
      ])

      Signs.Realtime.handle_info(:run_loop, %{@sign | tick_read: 0})
    end

    test "reads headways" do
      expect_audios([{"Southbound trains every 11 to 13 minutes.", nil}])
      Signs.Realtime.handle_info(:run_loop, %{@sign | tick_read: 0})
    end

    test "reads mixed predictions and headways" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :ashmont, arrival: 130)]
      end)

      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ -> [] end)

      expect_messages([
        {"Ashmont      2 min", "Southbound  trains every"},
        {"Ashmont      2 min", "Southbound  11 to 13 min"}
      ])

      expect_audios([
        {"The next, Ashmont, train; arrives in, 2, minutes.", nil},
        {"Southbound trains every 11 to 13 minutes.", nil}
      ])

      Signs.Realtime.handle_info(:run_loop, %{@mezzanine_sign | tick_read: 0})
    end

    test "reads custom messages" do
      expect(Engine.Config.Mock, :sign_config, fn _, _ ->
        {:static_text, {"custom", "message", "special message"}}
      end)

      expect_messages({"custom", "message"})
      expect_audios([{"special message", nil}])

      Signs.Realtime.handle_info(:run_loop, %{
        @sign
        | tick_read: 0,
          announced_custom_text: "special message"
      })
    end

    test "invalid custom messages" do
      expect(Engine.Config.Mock, :sign_config, fn _, _ ->
        {:static_text, {"bad", "long long long long message", "audio message"}}
      end)

      expect_messages({"bad", "long long long long mess"})
      expect_audios([{"audio message", nil}])
      Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "reads alerts" do
      expect(Engine.Alerts.Mock, :min_stop_status, fn _ -> :shuttles_closed_station end)
      expect_messages({"No Southbound svc", "Use shuttle bus"})
      expect_audios([{"No Southbound service. Use shuttle.", nil}])
      Signs.Realtime.handle_info(:run_loop, %{@sign | tick_read: 0, announced_alert: true})
    end

    test "reads approaching as 1 min" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(destination: :ashmont, arrival: 45, trip_id: "1"),
          prediction(destination: :ashmont, arrival: 130)
        ]
      end)

      expect_messages({"Ashmont      1 min", "Ashmont      2 min"})

      expect_audios([
        {"The next, Ashmont, train; arrives in, 1, minute.", nil},
        {"The following, Ashmont, train; arrives in, 2, minutes.", nil}
      ])

      Signs.Realtime.handle_info(:run_loop, %{@sign | tick_read: 0, announced_approachings: ["1"]})
    end

    test "reads approaching as 1 minute when on the bottom line and a different headsign" do
      # Note: This should be the default behavior for reading approaching trains, rather than a
      # special case.
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(destination: :ashmont, arrival: 0, stopped: 0, trip_id: "1"),
          prediction(destination: :braintree, arrival: 45, trip_id: "2")
        ]
      end)

      expect_messages({"Ashmont        BRD", "Braintree    1 min"})

      expect_audios([
        {"The next, Ashmont, train; is now boarding.", nil},
        {"The next, Braintree, train; arrives in, 1, minute.", nil}
      ])

      Signs.Realtime.handle_info(:run_loop, %{
        @sign
        | tick_read: 0,
          announced_approachings: ["1", "2"]
      })
    end

    test "reads both lines when the top line is arriving and heavy rail" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(destination: :ashmont, arrival: 15, trip_id: "1"),
          prediction(destination: :ashmont, arrival: 120)
        ]
      end)

      expect_messages({"Ashmont        ARR", "Ashmont      2 min"})

      expect_audios([
        {"The next, Ashmont, train; is now arriving.", nil},
        {"The following, Ashmont, train; arrives in, 2, minutes.", nil}
      ])

      Signs.Realtime.handle_info(:run_loop, %{
        @sign
        | tick_read: 0,
          announced_approachings: ["1"]
      })
    end

    test "reads both lines when the bottom line is arriving on a multi_source sign for heavy rail" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :ashmont, arrival: 120)]
      end)

      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :alewife, arrival: 15, trip_id: "1")]
      end)

      expect_messages({"Ashmont      2 min", "Alewife        ARR"})

      expect_audios([
        {"The next, Ashmont, train; arrives in, 2, minutes.", nil},
        {"The next, Alewife, train; is now arriving.", nil}
      ])

      Signs.Realtime.handle_info(:run_loop, %{@mezzanine_sign | tick_read: 0})
    end

    test "JFK mezzanine special case" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ -> [] end)

      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :alewife, arrival: 240, stop_id: "70086")]
      end)

      expect_messages([
        {"Southbound trains", "Every 11 to 13 min"},
        {"Alewife      4 min", "on Ashmont platform"}
      ])

      expect_audios([
        {"Southbound trains every 11 to 13 minutes.", nil},
        {"The next, Alewife, train; arrives in, 4, minutes; on the Ashmont platform.", nil}
      ])

      Signs.Realtime.handle_info(:run_loop, %{@jfk_mezzanine_sign | tick_read: 0})
    end

    test "JFK mezzanine platform TBD soon" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :ashmont, arrival: 380)]
      end)

      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(destination: :alewife, arrival: 440, stop_id: "70086"),
          prediction(destination: :alewife, arrival: 650, stop_id: "70096"),
          prediction(destination: :alewife, arrival: 1000, stop_id: "70096")
        ]
      end)

      expect_messages([
        {"Ashmont      6 min", "Alewife      7 min"},
        {"Ashmont      6 min", "Alewife (Platform TBD)"}
      ])

      expect_audios([
        {"The next, Ashmont, train; arrives in, 6, minutes.", nil},
        {"The next, Alewife, train; arrives in, 7, minutes. We will announce the platform for boarding soon.",
         nil}
      ])

      Signs.Realtime.handle_info(:run_loop, %{@jfk_mezzanine_sign | tick_read: 0})
    end

    test "JFK mezzanine platform TBD later" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :ashmont, arrival: 120)]
      end)

      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(destination: :alewife, arrival: 650, stop_id: "70086"),
          prediction(destination: :alewife, arrival: 1000, stop_id: "70096")
        ]
      end)

      expect_messages([
        {"Ashmont      2 min", "Alewife     11 min"},
        {"Ashmont      2 min", "Alewife (Platform TBD)"}
      ])

      expect_audios([
        {"The next, Ashmont, train; arrives in, 2, minutes.", nil},
        {"The next, Alewife, train; arrives in, 11, minutes. We will announce the platform for boarding when the train is closer.",
         nil}
      ])

      Signs.Realtime.handle_info(:run_loop, %{@jfk_mezzanine_sign | tick_read: 0})
    end

    test "JFK mezzanine platform announces platform when arrival is imminent" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :ashmont, arrival: 120)]
      end)

      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(destination: :alewife, arrival: 650, stop_id: "70086"),
          prediction(destination: :alewife, arrival: 0, stop_id: "70096", trip_id: "1")
        ]
      end)

      expect_messages([
        {"Ashmont      2 min", "Alewife (B)    ARR"},
        {"Ashmont      2 min", "Alewife (Braintree plat)"}
      ])

      expect_audios([
        {"The next, Ashmont, train; arrives in, 2, minutes.", nil},
        {"The next, Alewife, train; is now arriving; on the Braintree platform.", nil}
      ])

      Signs.Realtime.handle_info(:run_loop, %{@jfk_mezzanine_sign | tick_read: 0})
    end

    test "JFK mezzanine shows platform when all predictions to Alewife use same platform" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :ashmont, arrival: 120)]
      end)

      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(destination: :alewife, arrival: 380, stop_id: "70086"),
          prediction(destination: :alewife, arrival: 650, stop_id: "70086"),
          prediction(destination: :alewife, arrival: 750, stop_id: "70086"),
          prediction(destination: :alewife, arrival: 660, stop_id: "70086"),
          prediction(destination: :alewife, arrival: 760, stop_id: "70086")
        ]
      end)

      expect_messages([
        {"Ashmont      2 min", "Alewife (A)  6 min"},
        {"Ashmont      2 min", "Alewife (Ashmont plat)"}
      ])

      expect_audios([
        {"The next, Ashmont, train; arrives in, 2, minutes.", nil},
        {"The next, Alewife, train; arrives in, 6, minutes; on the Ashmont platform.", nil}
      ])

      Signs.Realtime.handle_info(:run_loop, %{@jfk_mezzanine_sign | tick_read: 0})
    end

    test "JFK mezzanine shows platform for temporary terminal" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ -> [] end)

      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        # At Ashmont, heading to temporary terminal Park St
        [prediction(destination: :park_street, arrival: 240, stop_id: "70086")]
      end)

      expect_messages([
        {"Southbound trains", "Every 11 to 13 min"},
        {"Park St      4 min", "on Ashmont platform"}
      ])

      expect_audios([
        {"Southbound trains every 11 to 13 minutes.", nil},
        {"The next, Park Street, train; arrives in, 4, minutes; on the Ashmont platform.", nil}
      ])

      Signs.Realtime.handle_info(:run_loop, %{@jfk_mezzanine_sign | tick_read: 0})
    end

    test "prevents showing predictions that count up by 1" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(arrival: 180, destination: :ashmont)]
      end)

      expect_messages({"Ashmont      2 min", ""})

      Signs.Realtime.handle_info(:run_loop, %{
        @sign
        | prev_predictions: [prediction(arrival: 120, destination: :ashmont)]
      })
    end

    test "When sign in full am suppression, show timestamp" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(arrival: 180, destination: :ashmont)]
      end)

      expect_messages({"Southbound train", "due 5:00"})
      expect_audios([{"The first, Southbound, train; departs at 5:00.", nil}])
      expect(Engine.ScheduledHeadways.Mock, :display_headways?, fn _, _, _ -> false end)

      Signs.Realtime.handle_info(:run_loop, %{
        @sign
        | current_time_fn: fn -> datetime(~T[04:00:00]) end,
          tick_read: 0
      })
    end

    test "When sign in partial am suppression shows mid-trip and terminal predictions but filters out reverse predictions" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(destination: :ashmont, arrival: 120, type: :reverse),
          prediction(destination: :ashmont, arrival: 240, type: :terminal)
        ]
      end)

      expect_messages({"Ashmont      4 min", ""})

      Signs.Realtime.handle_info(:run_loop, %{
        @sign
        | current_time_fn: fn -> datetime(~T[04:30:00]) end
      })
    end

    test "When sign in partial am suppression, no valid predictions, and within range of upper headway, show headways" do
      expect(Engine.Config.Mock, :headway_config, fn _, _ ->
        %{@headway_config | range_low: 9}
      end)

      expect_messages({"Southbound trains", "Every 9 to 13 min"})

      Signs.Realtime.handle_info(:run_loop, %{
        @sign
        | current_time_fn: fn -> datetime(~T[04:50:00]) end
      })
    end

    test "When sign in partial am suppression, no valid predictions, but not within range of upper headway, show timestamp" do
      expect_messages({"Southbound train", "due 5:00"})
      expect(Engine.ScheduledHeadways.Mock, :display_headways?, fn _, _, _ -> false end)

      Signs.Realtime.handle_info(:run_loop, %{
        @sign
        | current_time_fn: fn -> datetime(~T[04:45:00]) end
      })
    end

    test "When sign in partial am suppression, filters stopped predictions based on prediction type" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(destination: :ashmont, arrival: 120, stopped: 2, type: :reverse),
          prediction(
            destination: :ashmont,
            arrival: 240,
            stopped: 3,
            trip_id: "1",
            type: :terminal
          )
        ]
      end)

      expect_messages({"Ashmont", "Stopped 3 stops away"})

      Signs.Realtime.handle_info(:run_loop, %{
        @sign
        | current_time_fn: fn -> datetime(~T[04:30:00]) end,
          announced_stalls: [{"1", 3}]
      })
    end

    test "mezzanine sign, full am suppression" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(arrival: 180, destination: :ashmont)]
      end)

      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ -> [] end)
      expect(Engine.ScheduledHeadways.Mock, :display_headways?, 2, fn _, _, _ -> false end)

      expect_messages([{"Northbound train", "due 5:00"}, {"Southbound train", "due 5:00"}])

      Signs.Realtime.handle_info(:run_loop, %{
        @mezzanine_sign
        | current_time_fn: fn -> datetime(~T[04:00:00]) end
      })
    end

    test "mezzanine sign, one line in full am suppression, one line in partial am suppression defaulting to headways" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(arrival: 180, destination: :ashmont, type: :reverse)]
      end)

      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ -> [] end)

      expect(Engine.ScheduledHeadways.Mock, :get_first_scheduled_departure, fn _ ->
        datetime(~T[05:30:00])
      end)

      expect(Engine.ScheduledHeadways.Mock, :display_headways?, fn _, _, _ -> false end)

      expect(Engine.ScheduledHeadways.Mock, :get_first_scheduled_departure, fn _ ->
        datetime(~T[05:00:00])
      end)

      expect(Engine.ScheduledHeadways.Mock, :display_headways?, fn _, _, _ -> true end)

      expect_messages([
        {"Northbound train", "due 5:30"},
        {"Southbound trains", "Every 11 to 13 min"}
      ])

      Signs.Realtime.handle_info(:run_loop, %{
        @mezzanine_sign
        | current_time_fn: fn -> datetime(~T[04:50:00]) end
      })
    end

    test "mezzanine sign, early am, both lines in partial am suppression defaulting to headways" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(arrival: 180, destination: :ashmont, type: :reverse)]
      end)

      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ -> [] end)

      expect(Engine.Config.Mock, :headway_config, 2, fn _, _ ->
        %{@headway_config | range_low: 9}
      end)

      expect_messages({"Red line trains", "Every 9 to 13 min"})
      expect_audios([{"Red line trains every 9 to 13 minutes.", nil}])

      Signs.Realtime.handle_info(:run_loop, %{
        @mezzanine_sign
        | current_time_fn: fn -> datetime(~T[04:50:00]) end,
          tick_read: 0
      })
    end

    test "mezzanine sign, early am, one line showing prediction, one line default to paging headway" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ -> [] end)

      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(arrival: 180, destination: :ashmont)]
      end)

      expect_messages([
        {"Ashmont      3 min", "Northbound  trains every"},
        {"Ashmont      3 min", "Northbound  11 to 13 min"}
      ])

      Signs.Realtime.handle_info(:run_loop, %{
        @mezzanine_sign
        | current_time_fn: fn -> datetime(~T[04:50:00]) end
      })
    end

    test "mezzanine sign, early am, one line showing prediction, one line showing timestamp" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ -> [] end)

      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(arrival: 180, destination: :ashmont)]
      end)

      expect(Engine.ScheduledHeadways.Mock, :display_headways?, 2, fn _, _, _ -> false end)

      expect_messages({"Ashmont      3 min", "Northbound due 5:00"})

      Signs.Realtime.handle_info(:run_loop, %{
        @mezzanine_sign
        | current_time_fn: fn -> datetime(~T[04:30:00]) end
      })
    end

    test "JFK mezzanine, early am, southbound on timestamp and Alewife on platform prediction" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ -> [] end)

      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :alewife, arrival: 240, stop_id: "70086")]
      end)

      expect(Engine.ScheduledHeadways.Mock, :display_headways?, 2, fn _, _, _ -> false end)

      expect_messages([
        {"Southbound train", "due 5:00"},
        {"Alewife      4 min", "on Ashmont platform"}
      ])

      Signs.Realtime.handle_info(:run_loop, %{
        @jfk_mezzanine_sign
        | current_time_fn: fn -> datetime(~T[04:30:00]) end
      })
    end

    test "JFK mezzanine, early am, southbound on headways and Alewife on platform prediction" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ -> [] end)

      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :alewife, arrival: 240, stop_id: "70086")]
      end)

      expect_messages([
        {"Southbound trains", "Every 11 to 13 min"},
        {"Alewife      4 min", "on Ashmont platform"}
      ])

      Signs.Realtime.handle_info(:run_loop, %{
        @jfk_mezzanine_sign
        | current_time_fn: fn -> datetime(~T[04:50:00]) end
      })
    end

    test "JFK mezzanine, early am, filtered platform prediction and headways returns full page headways" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ -> [] end)

      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(
            destination: :alewife,
            arrival: 240,
            stop_id: "70086",
            type: :reverse
          )
        ]
      end)

      expect_messages({"Red line trains", "Every 11 to 13 min"})

      Signs.Realtime.handle_info(:run_loop, %{
        @jfk_mezzanine_sign
        | current_time_fn: fn -> datetime(~T[04:50:00]) end
      })
    end

    test "JFK mezzanine, early am, valid platform prediction and non suppressed headway gets passed through" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ -> [] end)

      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :alewife, arrival: 240, stop_id: "70086")]
      end)

      expect(Engine.ScheduledHeadways.Mock, :get_first_scheduled_departure, fn _ ->
        datetime(~T[04:30:00])
      end)

      expect(Engine.ScheduledHeadways.Mock, :get_first_scheduled_departure, fn _ ->
        datetime(~T[05:00:00])
      end)

      expect_messages([
        {"Southbound trains", "Every 11 to 13 min"},
        {"Alewife      4 min", "on Ashmont platform"}
      ])

      Signs.Realtime.handle_info(:run_loop, %{
        @jfk_mezzanine_sign
        | current_time_fn: fn -> datetime(~T[04:50:00]) end
      })
    end

    test "Identifies new Red Line Cars" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(
            destination: :ashmont,
            arrival: 45,
            trip_id: "1",
            multi_carriage_details:
              make_carriage_details([
                {"1900", "1"},
                {"1901", "1"},
                {"1902", "1"},
                {"1903", "1"},
                {"1905", "1"},
                {"1904", "1"}
              ])
          )
        ]
      end)

      expect_messages({"Ashmont      1 min", ""})

      expect_audios([
        {"Attention passengers: The next, Ashmont, train; is now approaching; with all new Red Line cars. Please stand back from the platform edge.",
         "Ashmont train is now approaching, with all new Red Line cars. Please stand back from the platform edge."}
      ])

      Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "Identifies old Red Line Cars" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(
            destination: :ashmont,
            arrival: 45,
            trip_id: "1",
            multi_carriage_details:
              make_carriage_details([
                {"1706", "1"},
                {"1707", "1"},
                {"1502", "1"},
                {"1503", "1"},
                {"1750", "1"},
                {"1751", "1"}
              ])
          )
        ]
      end)

      expect_messages({"Ashmont      1 min", ""})

      expect_audios([
        {"Attention passengers: The next, Ashmont, train; is now approaching. Please stand back from the platform edge.",
         "Ashmont train is now approaching. Please stand back from the platform edge."}
      ])

      Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "announces four-car trains" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(destination: :braintree, arrival: 45, four_cars?: true),
          prediction(destination: :ashmont, arrival: 180)
        ]
      end)

      expect_messages({"Braintree    1 min", "4 cars     Move to front"})

      expect_audios([
        {"Attention passengers: The next, Braintree, train; is now approaching. It is a shorter 4-car train. Move toward the front of the train to board, and stand back from the platform edge.",
         "Shorter 4 car Braintree train now approaching. Please move to front of the train to board."}
      ])

      Signs.Realtime.handle_info(:run_loop, @sign)
    end

    test "shows four-car messages" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(destination: :braintree, arrival: 130, four_cars?: true),
          prediction(destination: :ashmont, arrival: 180)
        ]
      end)

      expect_messages({"Braintree    2 min", "4 cars     Move to front"})

      expect_audios([
        {"The next, Braintree, train; arrives in, 2, minutes. It is a shorter 4-car train. Move toward the front of the train to board, and stand back from the platform edge.",
         nil}
      ])

      Signs.Realtime.handle_info(:run_loop, %{@sign | tick_read: 0})
    end

    test "doesn't show four-car messages at terminals when not boarding" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(
            stop_id: "70061",
            destination: :braintree,
            seconds_until_departure: 130,
            four_cars?: true
          ),
          prediction(destination: :braintree, seconds_until_departure: 180)
        ]
      end)

      expect_messages({"Braintree    2 min", "Braintree    3 min"})

      expect_audios([
        {"The next, Braintree, train; departs in, 2, minutes.", nil},
        {"The following, Braintree, train; departs in, 3, minutes.", nil}
      ])

      Signs.Realtime.handle_info(:run_loop, %{@alewife_sign | tick_read: 0})
    end

    test "announces special four car train boarding message at Braintree/Alewife" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(
            stop_id: "70061",
            destination: :braintree,
            stopped: 0,
            seconds_until_arrival: -1,
            seconds_until_departure: 60,
            four_cars?: true
          ),
          prediction(destination: :braintree, seconds_until_departure: 180)
        ]
      end)

      expect_messages({"Braintree      BRD", "Braintree    3 min"})

      expect_audios([
        {"The next, Braintree, train; is now boarding. It is a shorter 4-car train. You may have to move to a different part of the platform to board.",
         nil}
      ])

      Signs.Realtime.handle_info(:run_loop, %{@alewife_sign | tick_read: 0})
    end

    test "shows four-car messages at Ashmont northbound terminal specifically" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(
            stop_id: "70094",
            destination: :alewife,
            seconds_until_departure: 130,
            four_cars?: true
          )
        ]
      end)

      expect_messages({"Alewife      2 min", "4 cars     Move to front"})

      expect_audios([
        {"The next, Alewife, train; departs in, 2, minutes. It is a shorter 4-car train. Move toward the front of the train to board, and stand back from the platform edge.",
         nil}
      ])

      Signs.Realtime.handle_info(:run_loop, %{@ashmont_sign | tick_read: 0})
    end

    test "doesn't show four-car messages at mezzanines" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :braintree, seconds_until_departure: 130, four_cars?: true)]
      end)

      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :alewife, seconds_until_departure: 430, four_cars?: true)]
      end)

      expect_messages({"Braintree    2 min", "Alewife      7 min"})

      expect_audios([
        {"The next, Braintree, train; arrives in, 2, minutes.", nil},
        {"The next, Alewife, train; arrives in, 7, minutes.", nil}
      ])

      Signs.Realtime.handle_info(:run_loop, %{@mezzanine_sign | tick_read: 0})
    end

    test "mezzanine sign, headways and shuttle alert" do
      expect(Engine.Alerts.Mock, :min_stop_status, fn _ -> :none end)
      expect(Engine.Alerts.Mock, :min_stop_status, fn _ -> :shuttles_closed_station end)

      expect_messages([
        {"Northbound trains", "Every 11 to 13 min"},
        {"No Southbound svc", "Use shuttle bus"}
      ])

      expect_audios([{"No Southbound service. Use shuttle.", nil}])
      Signs.Realtime.handle_info(:run_loop, @multi_route_mezzanine_sign)
    end

    test "mezzanine sign, non-shuttle alert and headways" do
      expect(Engine.Alerts.Mock, :min_stop_status, fn _ -> :suspension_closed_station end)
      expect(Engine.Alerts.Mock, :min_stop_status, fn _ -> :none end)

      expect_messages([
        {"Northbound  no svc", "Southbound  trains every"},
        {"Northbound  no svc", "Southbound  11 to 13 min"}
      ])

      expect_audios([{"No Northbound service.", nil}])
      Signs.Realtime.handle_info(:run_loop, @mezzanine_sign)
    end

    test "multi-route mezzanine sign, different headways" do
      expect(Engine.Config.Mock, :headway_config, fn _, _ -> %{@headway_config | range_low: 9} end)

      expect(Engine.Config.Mock, :headway_config, fn _, _ -> %{@headway_config | range_low: 7} end)

      expect_messages([
        {"Northbound trains", "Every 9 to 13 min"},
        {"Southbound trains", "Every 7 to 13 min"}
      ])

      Signs.Realtime.handle_info(:run_loop, @multi_route_mezzanine_sign)
    end

    test "mezzanine sign, shuttle alert flips to bottom" do
      expect(Engine.Alerts.Mock, :min_stop_status, fn _ -> :shuttles_closed_station end)
      expect(Engine.Alerts.Mock, :min_stop_status, fn _ -> :none end)

      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ -> [] end)

      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :alewife, arrival: 240)]
      end)

      expect_messages({"Alewife      4 min", "Northbound   use shuttle"})
      expect_audios([{"No Northbound service. Use shuttle.", nil}])
      Signs.Realtime.handle_info(:run_loop, @mezzanine_sign)
    end

    test "JFK platform" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(destination: :alewife, stop_id: "70086", arrival: 240),
          prediction(destination: :alewife, stop_id: "70086", arrival: 540)
        ]
      end)

      expect_messages({"Alewife      4 min", "Alewife      9 min"})

      expect_audios([
        {"The next, Alewife, train; on the Ashmont platform; arrives in, 4, minutes.", nil},
        {"The following, Alewife, train; on the Ashmont platform; arrives in, 9, minutes.", nil}
      ])

      Signs.Realtime.handle_info(:run_loop, %{@sign | tick_read: 0})
    end

    test "track numbers" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(destination: :forest_hills, stop_id: "Oak Grove-01", arrival: 240),
          prediction(destination: :forest_hills, stop_id: "Oak Grove-01", arrival: 400)
        ]
      end)

      expect_messages({"Frst Hills   4 min", "On track 1"})
      expect_audios([{"The next, Forest Hills, train; arrives in, 4, minutes; on track 1.", nil}])
      Signs.Realtime.handle_info(:run_loop, %{@sign | tick_read: 0})
    end

    test "When train is stopped at a non-terminal and we are very close to the departure time, show BRD regardless of stopped_at_predicted_stop" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(
            destination: :forest_hills,
            seconds_until_arrival: -1,
            seconds_until_departure: 9,
            trip_id: "3",
            stopped_at_predicted_stop?: false
          )
        ]
      end)

      expect_messages({"Frst Hills     BRD", ""})
      expect_audios([{"The next, Forest Hills, train; is now boarding.", nil}])
      Signs.Realtime.handle_info(:run_loop, %{@sign | tick_read: 0})
    end

    test "green line trunk" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ -> [] end)

      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [
          prediction(destination: :government_center_c, arrival: 700),
          prediction(destination: :government_center_c, arrival: 900)
        ]
      end)

      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :union_square, arrival: 440)]
      end)

      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :medford_tufts, arrival: 540)]
      end)

      expect(Engine.Alerts.Mock, :min_stop_status, fn _ -> :suspension_closed_station end)
      expect(Engine.Alerts.Mock, :min_stop_status, 3, fn _ -> :none end)

      expect_messages([
        {"D-Union Sq   7 min", "E-Med/Tufts  9 min"},
        {"D-Union Sq   7 min", "C-Gov't Ctr 12 min"},
        {"D-Union Sq   7 min", "B-Gov't Ctr   no service"}
      ])

      expect_audios([
        {"The next, D, train to, Union Square; arrives in, 7, minutes.", nil},
        {"The next, E, train to, Medford/Tufts; arrives in, 9, minutes.", nil},
        {"The next, C, train to, Government Center; arrives in, 12, minutes.", nil},
        {"No, B, branch service to, Government Center.", nil}
      ])

      Signs.Realtime.handle_info(:run_loop, %{
        @gl_trunk_sign
        | tick_read: 0,
          announced_alert: true
      })
    end

    test "green line trunk, full page fallback" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :government_center_b, arrival: 240, stopped: 2, trip_id: "b")]
      end)

      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :government_center_c, arrival: 700, stopped: 5, trip_id: "c")]
      end)

      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :union_square, arrival: 440)]
      end)

      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :medford_tufts, arrival: 540)]
      end)

      expect_messages([
        {"B-Gov't Ctr", "Stopped 2 stops away"},
        {"D-Union Sq   7 min", "E-Med/Tufts  9 min"},
        {"C-Gov't Ctr", "Stopped 5 stops away"}
      ])

      Signs.Realtime.handle_info(:run_loop, %{
        @gl_trunk_sign
        | announced_stalls: [{"b", 2}, {"c", 5}]
      })
    end

    test "delay announcements" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :ashmont, arrival: 240)]
      end)

      expect(Engine.Alerts.Mock, :all_alerts, fn ->
        [
          %Alerts.Alert{
            id: "a",
            cause: "TRAFFIC",
            effect: "DELAY",
            severity: 6,
            updated_at: DateTime.utc_now(),
            informed_entities: [%{route_id: "Red", direction_id: 0, stop_id: nil}]
          }
        ]
      end)

      expect_messages({"Ashmont      4 min", ""})

      expect_audios([
        {"The next, Ashmont, train; arrives in, 4, minutes.", nil},
        {"Trains are experiencing delays of about 25 minutes due to traffic.",
         "Trains are experiencing delays of about 25 minutes due to traffic."}
      ])

      Signs.Realtime.handle_info(:run_loop, %{@sign | tick_read: 0})
    end

    test "doesn't announce delays that don't match the config" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :ashmont, arrival: 240)]
      end)

      expect(Engine.Alerts.Mock, :all_alerts, fn ->
        [
          %Alerts.Alert{
            id: "a",
            cause: "TRAFFIC",
            effect: "DELAY",
            severity: 6,
            updated_at: DateTime.utc_now(),
            informed_entities: [%{route_id: "Red", direction_id: 0, stop_id: "Other"}]
          }
        ]
      end)

      expect_messages({"Ashmont      4 min", ""})
      expect_audios([{"The next, Ashmont, train; arrives in, 4, minutes.", nil}])
      Signs.Realtime.handle_info(:run_loop, %{@sign | tick_read: 0})
    end

    test "doesn't announce delays when overridden by a PA message" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(destination: :ashmont, arrival: 240)]
      end)

      expect(Engine.Alerts.Mock, :all_alerts, fn ->
        [
          %Alerts.Alert{
            id: "a",
            cause: "TRAFFIC",
            effect: "DELAY",
            severity: 6,
            updated_at: DateTime.utc_now(),
            informed_entities: [%{route_id: "Red", direction_id: 0, stop_id: nil}]
          }
        ]
      end)

      expect(Engine.PaMessages.Mock, :all_pa_messages, fn ->
        [%PaMessages.PaMessage{alert_id: "a"}]
      end)

      expect_messages({"Ashmont      4 min", ""})
      expect_audios([{"The next, Ashmont, train; arrives in, 4, minutes.", nil}])
      Signs.Realtime.handle_info(:run_loop, %{@sign | tick_read: 0})
    end
  end

  describe "decrement_ticks/1" do
    test "decrements all the ticks when all of them dont need to be reset" do
      sign = %{
        @sign
        | tick_read: 100
      }

      sign = Signs.Realtime.decrement_ticks(sign)

      assert sign.tick_read == 99
    end
  end

  describe "Union Sq alert messaging" do
    setup do
      stub(Engine.Config.Mock, :sign_config, fn _, _ -> :auto end)
      stub(Engine.Config.Mock, :headway_config, fn _, _ -> @headway_config end)
      stub(Engine.ScheduledHeadways.Mock, :display_headways?, fn _, _, _ -> false end)
      stub(Engine.Alerts.Mock, :min_stop_status, fn _ -> :shuttles_transfer_station end)
      stub(Engine.Predictions.Mock, :for_stop, fn _, _, _ -> [] end)
      stub(Engine.LastTrip.Mock, :is_last_trip?, fn _ -> false end)
      stub(Engine.LastTrip.Mock, :get_recent_departures, fn _ -> %{} end)

      stub(Engine.ScheduledHeadways.Mock, :get_first_scheduled_departure, fn _ ->
        datetime(~T[05:00:00])
      end)

      stub(Engine.ScheduledHeadways.Mock, :get_last_scheduled_departure, fn _ ->
        datetime(~D[2023-01-02], ~T[02:00:00])
      end)

      :ok
    end

    test "Defaults to use routes message" do
      sign = %{
        @sign
        | pa_ess_loc: "GUNS",
          text_zone: "GUNS-x"
      }

      expect_messages({"No Southbound svc", "Use Routes 87, 91 or 109"})
      expect_audios([{"No Southbound service. Use Routes 87, 91, or 109", nil}])
      Signs.Realtime.handle_info(:run_loop, sign)
    end
  end

  describe "Last Trip of the Day" do
    setup do
      stub(Engine.Config.Mock, :sign_config, fn _, _ -> :auto end)
      stub(Engine.Alerts.Mock, :min_stop_status, fn _ -> :none end)
      stub(Engine.Alerts.Mock, :all_alerts, fn -> [] end)
      stub(Engine.Predictions.Mock, :for_stop, fn _, _, _ -> [] end)
      stub(Engine.LastTrip.Mock, :is_last_trip?, fn _ -> true end)

      stub(Engine.LastTrip.Mock, :get_recent_departures, fn _ ->
        %{"a" => datetime(~D[2022-12-31], ~T[23:55:00])}
      end)

      stub(Engine.Config.Mock, :headway_config, fn _, _ -> @headway_config end)
      stub(Engine.ScheduledHeadways.Mock, :display_headways?, fn _, _, _ -> false end)

      stub(Engine.ScheduledHeadways.Mock, :get_first_scheduled_departure, fn _ ->
        datetime(~D[2022-12-31], ~T[05:00:00])
      end)

      stub(Engine.ScheduledHeadways.Mock, :get_last_scheduled_departure, fn _ ->
        datetime(~T[02:00:00])
      end)

      stub(Engine.PaMessages.Mock, :all_pa_messages, fn -> [] end)

      :ok
    end

    test "multi-route mezzanine sign, both sides closed" do
      expect_messages({"Station closed", "Service ended for night"})
      expect_audios([{"Train service has ended for the night.", nil}])

      Signs.Realtime.handle_info(:run_loop, %{
        @multi_route_mezzanine_sign
        | tick_read: 0,
          current_time_fn: &fake_midnight_fn/0
      })
    end

    test "single-route mezzanine sign, both sides closed" do
      sign = %{
        @mezzanine_sign
        | tick_read: 0,
          current_time_fn: &fake_midnight_fn/0
      }

      expect_messages({"No Red Line", "Service ended for night"})
      expect_audios([{"Red line service has ended for the night.", nil}])
      Signs.Realtime.handle_info(:run_loop, sign)
    end

    test "No service goes on bottom line when top line fits in 18 chars or less" do
      sign = %{
        @mezzanine_sign
        | tick_read: 0,
          announced_stalls: [{"a", 8}],
          current_time_fn: &fake_midnight_fn/0
      }

      expect(Engine.Predictions.Mock, :for_stop, fn "1", _, 0 ->
        [prediction(destination: :mattapan, arrival: 1100, stopped: 8, trip_id: "a")]
      end)

      expect(Engine.Predictions.Mock, :for_stop, fn "2", _, 0 ->
        []
      end)

      expect(Engine.LastTrip.Mock, :get_recent_departures, 4, fn
        "1" -> %{"a" => datetime(~D[2022-12-31], ~T[23:55:00])}
        "2" -> %{"b" => datetime(~D[2022-12-31], ~T[23:55:00])}
      end)

      expect(Engine.LastTrip.Mock, :is_last_trip?, fn "a" -> false end)
      expect(Engine.LastTrip.Mock, :is_last_trip?, fn "b" -> true end)
      expect_messages({"Southbound  No Svc", "Mattapan    8 stops away"})

      expect_audios([
        {"The next, Mattapan, train; is stopped, 8, stops away.", nil},
        {"Southbound service has ended for the night.", nil}
      ])

      Signs.Realtime.handle_info(:run_loop, sign)
    end

    test "No service goes on top line when bottom line needs more than 18 characters" do
      sign = %{
        @jfk_mezzanine_sign
        | tick_read: 0,
          current_time_fn: &fake_midnight_fn/0
      }

      expect(Engine.Predictions.Mock, :for_stop, fn "1", _, 0 ->
        []
      end)

      expect(Engine.Predictions.Mock, :for_stop, fn "70086", _, 1 ->
        [prediction(destination: :alewife, arrival: 240, stop_id: "70086")]
      end)

      expect(Engine.LastTrip.Mock, :get_recent_departures, 4, fn
        "1" -> %{"a" => datetime(~D[2022-12-31], ~T[23:55:00])}
        "70086" -> %{"b" => datetime(~D[2022-12-31], ~T[23:55:00])}
      end)

      expect(Engine.LastTrip.Mock, :is_last_trip?, fn "a" -> true end)
      expect(Engine.LastTrip.Mock, :is_last_trip?, fn "b" -> false end)

      expect_messages([
        {"Southbound  No Svc", "Alewife (A)  4 min"},
        {"Southbound  No Svc", "Alewife (Ashmont plat)"}
      ])

      expect_audios([
        {"Southbound service has ended for the night.", nil},
        {"The next, Alewife, train; arrives in, 4, minutes; on the Ashmont platform.", nil}
      ])

      Signs.Realtime.handle_info(:run_loop, sign)
    end

    test "Red line trunk service doesn't end after one last trip" do
      expect_messages({"", ""})

      Signs.Realtime.handle_info(:run_loop, %{
        @sign
        | configs: [%{Enum.at(@sign.configs, 0) | headway_group: "red_trunk"}]
      })
    end

    test "Red line trunk service ends after two last trips" do
      expect(Engine.LastTrip.Mock, :get_recent_departures, 2, fn _ ->
        %{
          "a" => datetime(~D[2022-12-31], ~T[23:55:00]),
          "b" => datetime(~D[2022-12-31], ~T[23:55:00])
        }
      end)

      expect_messages({"Service ended", "No Southbound trains"})

      Signs.Realtime.handle_info(:run_loop, %{
        @sign
        | configs: [%{Enum.at(@sign.configs, 0) | headway_group: "red_trunk"}],
          current_time_fn: &fake_midnight_fn/0
      })
    end
  end

  describe "PA messages" do
    setup do
      stub(Engine.Config.Mock, :sign_config, fn _, _ -> :auto end)
      stub(Engine.Config.Mock, :headway_config, fn _, _ -> @headway_config end)
      stub(Engine.Alerts.Mock, :min_stop_status, fn _ -> :none end)
      stub(Engine.Predictions.Mock, :for_stop, fn _, _, _ -> [] end)
      stub(Engine.ScheduledHeadways.Mock, :display_headways?, fn _, _, _ -> true end)
      stub(Engine.Locations.Mock, :for_vehicle, fn _ -> nil end)
      stub(Engine.LastTrip.Mock, :is_last_trip?, fn _ -> false end)
      stub(Engine.LastTrip.Mock, :get_recent_departures, fn _ -> %{} end)

      stub(Engine.ScheduledHeadways.Mock, :get_first_scheduled_departure, fn _ ->
        DateTime.new!(~D[2022-12-31], ~T[05:00:00], "Etc/UTC")
      end)

      :ok
    end

    test "Plays message if no prior plays" do
      expect(Engine.ScheduledHeadways.Mock, :get_last_scheduled_departure, fn ["1"] -> nil end)

      pa_message = %PaMessages.PaMessage{
        id: 1,
        visual_text: "A PA Message",
        audio_text: "A PA Message"
      }

      assert {:reply, {_, true}, _} =
               Signs.Realtime.handle_call({:play_pa_message, pa_message}, nil, @sign)
    end

    test "Plays message if interval has passed" do
      expect(Engine.ScheduledHeadways.Mock, :get_last_scheduled_departure, fn ["1"] -> nil end)

      pa_message = %PaMessages.PaMessage{
        id: 1,
        visual_text: "A PA Message",
        audio_text: "A PA Message",
        interval_in_ms: 120_000
      }

      sign = %{@sign | pa_message_plays: %{1 => ~U[2024-06-10 12:00:00.000Z]}}

      assert {:reply, {_, true}, _} =
               Signs.Realtime.handle_call({:play_pa_message, pa_message}, nil, sign)
    end

    test "Does not play if less than interval has passed" do
      expect(Engine.ScheduledHeadways.Mock, :get_last_scheduled_departure, fn ["1"] -> nil end)

      pa_message = %PaMessages.PaMessage{
        id: 1,
        visual_text: "A PA Message",
        audio_text: "A PA Message",
        interval_in_ms: 120_000
      }

      sign = %{@sign | pa_message_plays: %{1 => DateTime.utc_now()}}

      assert {:reply, {_, false}, _} =
               Signs.Realtime.handle_call({:play_pa_message, pa_message}, nil, sign)
    end

    test "Does not play if the sign is in overnight mode" do
      expect(Engine.ScheduledHeadways.Mock, :get_first_scheduled_departure, fn ["1"] ->
        ~U[2026-05-17 08:30:00Z]
      end)

      expect(Engine.ScheduledHeadways.Mock, :get_last_scheduled_departure, fn ["1"] ->
        ~U[2026-05-18 03:30:00Z]
      end)

      pa_message = %PaMessages.PaMessage{
        id: 1,
        visual_text: "A PA Message",
        audio_text: "A PA Message",
        interval_in_ms: 120_000
      }

      sign = %{@sign | current_time_fn: fn -> datetime(~D[2026-05-18], ~T[03:00:00]) end}

      assert {:reply, {_, false}, _} =
               Signs.Realtime.handle_call({:play_pa_message, pa_message}, nil, sign)
    end
  end

  describe "Overnight Period" do
    setup do
      stub(Engine.Config.Mock, :sign_config, fn _, _ -> :auto end)
      stub(Engine.Config.Mock, :headway_config, fn _, _ -> @headway_config end)
      stub(Engine.Alerts.Mock, :min_stop_status, fn _ -> :none end)
      stub(Engine.Alerts.Mock, :all_alerts, fn -> [] end)
      stub(Engine.Predictions.Mock, :for_stop, fn _, _, _ -> [] end)
      stub(Engine.ScheduledHeadways.Mock, :display_headways?, fn _, _, _ -> true end)
      stub(Engine.Locations.Mock, :for_vehicle, fn _ -> nil end)
      stub(Engine.LastTrip.Mock, :is_last_trip?, fn _ -> false end)
      stub(Engine.LastTrip.Mock, :get_recent_departures, fn _ -> %{} end)
      stub(Engine.PaMessages.Mock, :all_pa_messages, fn -> [] end)

      stub(Engine.ScheduledHeadways.Mock, :get_first_scheduled_departure, fn _ ->
        datetime(~D[2023-01-01], ~T[05:00:00])
      end)

      stub(Engine.ScheduledHeadways.Mock, :get_last_scheduled_departure, fn _ ->
        datetime(~D[2023-01-02], ~T[02:00:00])
      end)

      :ok
    end

    test "is not overnight period if last scheduled departure or first scheduled departure is nil" do
      stub(Engine.ScheduledHeadways.Mock, :get_first_scheduled_departure, fn _ ->
        nil
      end)

      stub(Engine.ScheduledHeadways.Mock, :get_last_scheduled_departure, fn _ ->
        nil
      end)

      expect(Engine.Alerts.Mock, :min_stop_status, fn _ -> :station_closure end)

      expect_messages({"No Southbound svc", ""})
      expect(PaEss.Updater.Mock, :play_message, 1, fn _, _, _, _ -> :ok end)

      Signs.Realtime.handle_info(:run_loop, %{
        @sign
        | current_time_fn: fn -> datetime(~D[2023-01-02], ~T[03:00:00]) end
      })
    end

    test "is not overnight period if in the thirty minute buffer" do
      expect(Engine.Alerts.Mock, :min_stop_status, fn _ -> :station_closure end)

      expect_messages({"No Southbound svc", ""})
      expect(PaEss.Updater.Mock, :play_message, 1, fn _, _, _, _ -> :ok end)

      Signs.Realtime.handle_info(:run_loop, %{
        @sign
        | current_time_fn: fn -> datetime(~D[2023-01-02], ~T[02:30:00]) end
      })
    end

    test "does not play alerts when in the overnight period" do
      expect(Engine.Alerts.Mock, :min_stop_status, fn _ -> :station_closure end)

      expect_messages({"Southbound trains", "Every 11 to 13 min"})
      expect(PaEss.Updater.Mock, :play_message, 0, fn _, _, _, _ -> :ok end)

      Signs.Realtime.handle_info(:run_loop, %{
        @sign
        | current_time_fn: fn -> datetime(~D[2023-01-02], ~T[03:00:00]) end
      })
    end

    test "still shows predictions if they exist during overnight period" do
      expect(Engine.Predictions.Mock, :for_stop, fn _, _, _ ->
        [prediction(arrival: 180, destination: :ashmont)]
      end)

      expect_messages({"Ashmont      3 min", ""})

      Signs.Realtime.handle_info(:run_loop, %{
        @sign
        | current_time_fn: fn -> datetime(~D[2023-01-02], ~T[03:00:00]) end
      })
    end

    test "does not show custom text during overnight period" do
      expect(Engine.Config.Mock, :sign_config, fn _, _ ->
        {:static_text, {"custom", "message", "custom message"}}
      end)

      expect_messages({"", ""})
      expect(PaEss.Updater.Mock, :play_message, 0, fn _, _, _, _ -> :ok end)

      Signs.Realtime.handle_info(:run_loop, %{
        @mezzanine_sign
        | current_time_fn: fn -> datetime(~D[2023-01-02], ~T[03:00:00]) end
      })
    end

    test "service ended shows if mezzanine sign, one config in overnight period and one has service ended" do
      in_overnight_period =
        %{"a" => datetime(~D[2023-01-02], ~T[02:00:00])}

      out_of_overnight_period =
        %{"a" => datetime(~D[2023-01-02], ~T[02:55:00])}

      stub(Engine.ScheduledHeadways.Mock, :display_headways?, fn _, _, _ -> false end)
      stub(Engine.LastTrip.Mock, :is_last_trip?, fn _ -> true end)

      stub(Engine.ScheduledHeadways.Mock, :get_last_scheduled_departure, fn _ ->
        in_overnight_period
      end)

      expect(Engine.LastTrip.Mock, :get_recent_departures, 4, fn
        "1" -> in_overnight_period
        "2" -> out_of_overnight_period
      end)

      expect_messages({"No Red Line", "Service ended for night"})
      expect_audios([{"Red line service has ended for the night.", nil}])

      Signs.Realtime.handle_info(:run_loop, %{
        @mezzanine_sign
        | tick_read: 0,
          current_time_fn: fn -> datetime(~D[2023-01-02], ~T[03:00:00]) end
      })
    end
  end

  defp expect_messages(messages) do
    expect(PaEss.Updater.Mock, :set_background_message, fn _, pages ->
      assert Enum.map(pages, fn {top, bottom, _} -> {top, bottom} end) == List.wrap(messages)
      :ok
    end)
  end

  defp expect_audios(tts_audios) do
    expect(PaEss.Updater.Mock, :play_message, fn _, tts_list, _, _ ->
      assert tts_audios == tts_list
      :ok
    end)
  end

  defp prediction(opts) do
    opts =
      opts ++
        case Keyword.get(opts, :destination) do
          :alewife ->
            [route_id: "Red", direction_id: 1, destination_stop_id: "alewife"]

          :ashmont ->
            [route_id: "Red", direction_id: 0, destination_stop_id: "ashmont"]

          :shawmut ->
            [route_id: "Red", direction_id: 0, destination_stop_id: "shawmut"]

          :braintree ->
            [route_id: "Red", direction_id: 0, destination_stop_id: "braintree"]

          :southbound ->
            [route_id: "Red", direction_id: 0, destination_stop_id: "southbound"]

          :park_street ->
            [route_id: "Red", direction_id: 1, destination_stop_id: "park_st"]

          :mattapan ->
            [route_id: "Mattapan", direction_id: 0, destination_stop_id: "mattapan"]

          :boston_college ->
            [route_id: "Green-B", direction_id: 0, destination_stop_id: "boston_college"]

          :cleveland_circle ->
            [route_id: "Green-C", direction_id: 0, destination_stop_id: "cleveland_circle"]

          :government_center_b ->
            [route_id: "Green-B", direction_id: 1, destination_stop_id: "government_center"]

          :government_center_c ->
            [route_id: "Green-C", direction_id: 1, destination_stop_id: "government_center"]

          :riverside ->
            [route_id: "Green-D", direction_id: 0, destination_stop_id: "riverside"]

          :union_square ->
            [route_id: "Green-D", direction_id: 1, destination_stop_id: "union_square"]

          :medford_tufts ->
            [route_id: "Green-E", direction_id: 1, destination_stop_id: "medford_tufts"]

          :wonderland ->
            [route_id: "Blue", direction_id: 1, destination_stop_id: "wonderland"]

          :forest_hills ->
            [route_id: "Orange", direction_id: 0, destination_stop_id: "forest_hills"]

          nil ->
            []
        end

    opts =
      opts ++
        case Keyword.get(opts, :arrival) do
          nil -> []
          sec -> [seconds_until_arrival: sec, seconds_until_departure: sec + 30]
        end

    opts =
      opts ++
        case Keyword.get(opts, :passthrough) do
          nil -> []
          sec -> [seconds_until_arrival: sec, schedule_relationship: :skipped]
        end

    opts =
      opts ++
        case Keyword.get(opts, :stopped) do
          nil ->
            []

          0 ->
            [stopped_at_predicted_stop: true]

          stops ->
            [stopped_at_predicted_stop: false, boarding_status: "Stopped #{stops} stop away"]
        end

    opts =
      opts ++
        if Keyword.get(opts, :four_cars?) do
          [
            multi_carriage_details:
              make_carriage_details([{"1706", "1"}, {"1707", "1"}, {"1502", "1"}, {"1503", "1"}])
          ]
        else
          []
        end

    %Predictions.Prediction{
      stop_id: Keyword.get(opts, :stop_id, "1"),
      seconds_until_arrival: Keyword.get(opts, :seconds_until_arrival),
      seconds_until_departure: Keyword.get(opts, :seconds_until_departure),
      direction_id: Keyword.get(opts, :direction_id, 0),
      schedule_relationship: Keyword.get(opts, :schedule_relationship),
      route_id: Keyword.get(opts, :route_id),
      trip_id: Keyword.get(opts, :trip_id, "123"),
      destination_stop_id: Keyword.get(opts, :destination_stop_id),
      stopped_at_predicted_stop?: Keyword.get(opts, :stopped_at_predicted_stop, false),
      boarding_status: Keyword.get(opts, :boarding_status),
      revenue_trip?: true,
      vehicle_id: "v1",
      multi_carriage_details: Keyword.get(opts, :multi_carriage_details),
      type: Keyword.get(opts, :type, :mid_trip)
    }
  end

  defp datetime(time), do: DateTime.new!(~D[2023-01-01], time, "America/New_York")
  defp datetime(date, time), do: DateTime.new!(date, time, "America/New_York")

  defp make_carriage_details(list) do
    Enum.map(list, fn {vehicle_id, occupancy_percentage} ->
      %Locations.CarriageDetails{
        label: vehicle_id,
        occupancy_percentage: occupancy_percentage
      }
    end)
  end
end
