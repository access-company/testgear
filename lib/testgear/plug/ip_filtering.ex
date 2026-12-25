# Copyright(c) 2015-2024 ACCESS CO., LTD. All rights reserved.

use Croma

defmodule Testgear.Plug.IpFiltering do
  @moduledoc """
  Plug to restrict access to all controller actions of testgear by IP address.

  Allowed IP ranges are read from `"ALLOWED_IP_RANGES"` field in the gear config
  (e.g. `["192.0.2.0/24", "198.51.100.1/32"]`), using `Antikythera.Plug.IpFiltering.check_by_gear_config/2`.
  Testgear is installable to any antikythera instance, so the restriction is opt-in:
  when the field is not set, all requests are allowed.
  Note that an empty list rejects all web requests.

  Gear-to-gear requests are always allowed, since testgear sends g2g requests to itself
  (e.g. `GET /json_via_g2g`) and g2g requests never come from outside of the antikythera instance.
  """

  alias Antikythera.Conn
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
      nil -> conn
      _   -> IpFiltering.check_by_gear_config(conn, field_name: @field_name, allow_g2g: true)
    end
  end
end
