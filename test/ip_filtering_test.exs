# Copyright(c) 2015-2024 ACCESS CO., LTD. All rights reserved.

defmodule Testgear.IpFilteringTest do
  use ExUnit.Case
  alias Antikythera.{IpAddress, G2gRequest}
  alias Antikythera.Plug.IpFiltering
  alias Antikythera.Test.{ConnHelper, GearConfigHelper}

  @field_name Testgear.Plug.IpFiltering.field_name()

  setup do
    current_config = Testgear.get_all_env()
    :meck.new(IpFiltering, [:passthrough])
    mock_check_by_gear_config()
    on_exit(fn ->
      :meck.unload()
      :ets.delete_all_objects(AntikytheraCore.Ets.ConfigCache.table_name())
      GearConfigHelper.set_config(current_config)
    end)
  end

  # `Antikythera.Plug.IpFiltering` checks IP addresses only when antikythera is compiled for cloud (or in antikythera's own tests).
  # In testgear's tests antikythera is compiled as a dependency, so the plug does nothing.
  # Hence the plug is mocked to check IP addresses as it does in the cloud.
  defp mock_check_by_gear_config() do
    test_pid = self()
    :meck.expect(IpFiltering, :check_by_gear_config, fn conn, opts ->
      send(test_pid, {:check_by_gear_config, opts})
      ranges = Testgear.get_env!(@field_name) |> Enum.map(&IpAddress.V4.parse_range!/1)
      IpFiltering.run_check(conn, opts, fn -> ranges end)
    end)
  end

  defp set_allowed_ip_ranges(ranges) do
    GearConfigHelper.set_config(Map.put(Testgear.get_all_env(), @field_name, ranges))
  end

  defp assert_rejected(res) do
    assert_received {:check_by_gear_config, opts}
    assert opts == [field_name: @field_name, allow_g2g: true]
    assert res.status == 401
    assert res.body   == "Access denied."
  end

  test "should allow all requests when allowed IP ranges are not set" do
    assert Req.get("/json").status == 200
    refute_received {:check_by_gear_config, _}
  end

  test "should reject web requests from outside of the allowed IP ranges" do
    set_allowed_ip_ranges(["192.0.2.0/24"])

    # Requests in whitebox tests come from 127.0.0.1.
    [
      Req.get("/json"),
      Req.post_json("/action1_with_plug", %{"plug" => "proceed"}),
      Req.get("/session"),
      Req.get("/basic_authentication_with_config"),
    ] |> Enum.each(&assert_rejected/1)

    catch_error Socket.spawn_link("/ws?name=ip_filtering_test")
    assert_received {:check_by_gear_config, _}
  end

  test "should allow web requests from within the allowed IP ranges" do
    set_allowed_ip_ranges(["192.0.2.0/24", "127.0.0.1/32"])
    assert Req.get("/json").status == 200
    assert_received {:check_by_gear_config, _}
  end

  test "should allow gear-to-gear requests" do
    set_allowed_ip_ranges(["192.0.2.0/24"])
    req = G2gRequest.new!(method: :get, path: "/json")
    res = Testgear.G2g.send(req, ConnHelper.make_conn().context)
    assert res.status == 200
    assert_received {:check_by_gear_config, _}
  end

  test "should apply IP filtering to all controllers" do
    set_allowed_ip_ranges(["192.0.2.0/24"])
    {:ok, modules} = :application.get_key(:testgear, :modules)
    controllers = Enum.filter(modules, fn mod ->
      Code.ensure_loaded!(mod)
      function_exported?(mod, :__action__, 2)
    end)
    assert Testgear.Controller.Hello in controllers
    assert Testgear.Websocket        in controllers

    Enum.each(controllers, fn controller ->
      # The action is never executed since the IP filtering plug rejects the request beforehand.
      conn = ConnHelper.make_conn(%{status: nil})
      assert_rejected_by_controller(controller.__action__(conn, :nonexistent_action), controller)
    end)
  end

  defp assert_rejected_by_controller(conn, controller) do
    assert_received {:check_by_gear_config, _}, "IP filtering is not applied to #{inspect(controller)}"
    assert conn.status == 401
  end
end
