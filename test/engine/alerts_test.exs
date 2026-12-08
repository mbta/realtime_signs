defmodule Engine.AlertsTest do
  use ExUnit.Case
  import ExUnit.CaptureLog

  describe "GenServer initialization" do
    test "GenServer starts up successfully" do
      {:ok, pid} =
        Engine.Alerts.start_link(
          gen_server_name: __MODULE__,
          stops_ets_table_name: :stops_ets_table_test,
          routes_ets_table_name: :routes_ets_table_test,
          alerts_ets_table_name: :alerts_ets_table_test
        )

      Process.sleep(50)
      assert Process.alive?(pid)

      log =
        capture_log(fn ->
          send(pid, :unknown_message)
          Process.sleep(50)
        end)

      assert Process.alive?(pid)
      assert log =~ "unhandled message"
    end
  end

  describe "stop_status returns ETS data inserted by periodic :fetch" do
    defmodule FakeAlertsFetcherHappy do
      @behaviour Engine.Alerts.Fetcher

      @impl true
      def get_statuses(_) do
        {:ok,
         %{
           :stop_statuses => %{
             "123" => :shuttles_closed_station,
             "234" => :shuttles_transfer_station,
             "70036" => :station_closure,
             "Oak Grove-01" => :none,
             "Oak Grove-02" => :none
           },
           :route_statuses => %{
             "Red" => :suspension_closed_station,
             "Green-B" => :suspension_closed_station
           },
           alerts: []
         }}
      end
    end

    defmodule FakeAlertsFetcherSad do
      @behaviour Engine.Alerts.Fetcher

      @impl true
      def get_statuses(_) do
        {:error, :didnt_work}
      end
    end

    test "works as described on the happy path" do
      tables = %{
        stops_table: :engine_alerts_test_happy_path_stops,
        routes_table: :engine_alerts_test_happy_path_routes,
        alerts_table: :engine_alerts_test_happy_path_alerts
      }

      state = %{
        tables: tables,
        fetcher: FakeAlertsFetcherHappy,
        fetch_ms: 30_000,
        all_route_ids: []
      }

      Engine.Alerts.create_tables(state)

      {:noreply, _state} = Engine.Alerts.handle_info(:fetch, state)

      assert Engine.Alerts.stop_status(tables.stops_table, "123") == :shuttles_closed_station

      assert Engine.Alerts.stop_status(tables.stops_table, "234") == :shuttles_transfer_station
      assert Engine.Alerts.stop_status(tables.stops_table, "n/a") == :none

      assert Engine.Alerts.min_stop_status(tables, ["n/a-1", "n/a-2"]) == :none

      assert Engine.Alerts.min_stop_status(tables, ["n/a-1", "123"]) ==
               :none

      assert Engine.Alerts.min_stop_status(tables, ["123", "234"]) ==
               :shuttles_transfer_station

      assert Engine.Alerts.route_status(tables.routes_table, "Red") ==
               :suspension_closed_station

      assert Engine.Alerts.route_status(tables.routes_table, "Orange") == :none
    end

    test "when alerts fetch fails, keeps the state" do
      tables = %{
        stops_table: :engine_alerts_test_sad_path_stops,
        routes_table: :engine_alerts_test_sad_path_routes,
        alerts_table: :engine_alerts_test_sad_path_alerts
      }

      state = %{
        tables: tables,
        fetcher: FakeAlertsFetcherSad,
        fetch_ms: 30_000,
        all_route_ids: []
      }

      Engine.Alerts.create_tables(state)
      :ets.insert(tables.stops_table, [{"abc", :shuttles_closed_station}])
      :ets.insert(tables.routes_table, [{"Red", :suspension}])

      log =
        capture_log(fn ->
          {:noreply, _state} = Engine.Alerts.handle_info(:fetch, state)
        end)

      assert log =~ "could not fetch"
      assert Engine.Alerts.stop_status(tables.stops_table, "abc") == :shuttles_closed_station
      assert Engine.Alerts.route_status(tables.routes_table, "Red") == :suspension
    end

    test "filters out platform stop ids when finding min alert for terminal station" do
      tables = %{
        stops_table: :engine_alerts_test_happy_path_stops,
        routes_table: :engine_alerts_test_happy_path_routes,
        alerts_table: :engine_alerts_test_happy_path_alerts
      }

      state = %{
        tables: tables,
        fetcher: FakeAlertsFetcherHappy,
        fetch_ms: 30_000,
        all_route_ids: []
      }

      Engine.Alerts.create_tables(state)

      {:noreply, _state} = Engine.Alerts.handle_info(:fetch, state)

      assert Engine.Alerts.stop_status(tables.stops_table, "70036") == :station_closure
      assert Engine.Alerts.stop_status(tables.stops_table, "Oak Grove-01") == :none
      assert Engine.Alerts.stop_status(tables.stops_table, "Oak Grove-02") == :none

      assert Engine.Alerts.min_stop_status(tables, ["70036", "Oak Grove-01", "Oak Grove-02"]) ==
               :station_closure
    end
  end
end
