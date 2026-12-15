defmodule Alerts.Alert do
  @type informed_entity :: %{
          route_id: String.t() | nil,
          stop_id: String.t() | nil,
          direction_id: 0 | 1 | nil
        }
  @type t :: %__MODULE__{
          id: String.t(),
          cause: String.t(),
          effect: String.t(),
          severity: non_neg_integer(),
          informed_entities: [informed_entity()],
          updated_at: DateTime.t()
        }

  @enforce_keys [:id, :cause, :effect, :severity, :informed_entities, :updated_at]
  defstruct @enforce_keys
end
