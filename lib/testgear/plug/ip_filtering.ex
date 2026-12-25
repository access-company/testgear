# Copyright(c) 2015-2024 ACCESS CO., LTD. All rights reserved.

use Croma

defmodule Testgear.Plug.IpFiltering do
  @moduledoc """
  Plug to restrict access to all controller actions of testgear by IP address.

  Allowed IP ranges are read from `"ALLOWED_IP_RANGES"` field in the gear config
  (e.g. `["192.0.2.0/24", "198.51.100.1/32"]`), and checked by `Antikythera.Plug.IpFiltering.check_by_static_ranges/2`.
  Testgear is installable to any antikythera instance, so the restriction is opt-in:
  when the field is not set, all requests are allowed.
  Note that an empty list rejects all web requests.

  Gear-to-gear requests are always allowed, since testgear sends g2g requests to itself
  (e.g. `GET /json_via_g2g`) and g2g requests never come from outside of the antikythera instance.

  Static assets under the `static_prefix` and responses from the error handlers in `Testgear.Controller.Error`
  (e.g. `no_route`) are not restricted, since antikythera returns them without running controller plugs.
  """

  alias Antikythera.{Conn, IpAddress}
  alias Antikythera.Plug.IpFiltering

  @field_name "ALLOWED_IP_RANGES"

  @doc """
  Name of the gear config field which holds the allowed IP ranges.
  """
  defun field_name() :: String.t(), do: @field_name

  @doc """
  Rejects web requests from outside of the allowed IP ranges with 401, if the ranges are set in the gear config.
  """
  defun check(conn :: v[Conn.t()], _opts :: Keyword.t()) :: Conn.t() do
    case Testgear.get_env(@field_name) do
      nil ->
        conn

      # Read the gear config only once here rather than using `IpFiltering.check_by_gear_config/2`,
      # which reads the gear config again and might see a different value.
      ranges ->
        parsed_ranges = Enum.map(ranges, &IpAddress.V4.parse_range!/1)
        IpFiltering.check_by_static_ranges(conn, ranges: parsed_ranges, allow_g2g: true)
    end
  end
end
