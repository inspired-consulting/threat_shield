defmodule ThreatShield.Scope do
  @moduledoc """
  Defined a scope for domain objects
  """
  alias ThreatShield.Accounts.User
  alias ThreatShield.Accounts.Organisation
  alias ThreatShield.Components.Component

  defstruct [
    :id,
    :user,
    :organisation,
    :membership,
    :component,
    :asset,
    :threat
  ]

  @doc """
  Defined a scope for an organisation and optionally a threat for this organisation.
  """
  def for(%User{} = user, %Organisation{} = org) do
    id = to_string(org.id)

    %__MODULE__{
      id: id,
      user: user,
      organisation: org,
      membership: Organisation.get_membership(org, user)
    }
  end

  def for(%User{} = user, %Organisation{} = org, context) when is_list(context) do
    id = to_string(org.id)

    %__MODULE__{
      id: id,
      user: user,
      organisation: org,
      membership: Organisation.get_membership(org, user),
      threat: context[:threat],
      component: context[:component],
      asset: context[:asset]
    }
  end

  @doc """
  Defined a scope for a component and optionally a threat for this component.
  """
  def for_component(
        %User{} = user,
        %Organisation{} = org,
        %Component{} = component
      ) do
    id = to_string(org.id) <> "-" <> to_string(component.id)

    %__MODULE__{
      id: id,
      user: user,
      organisation: org,
      membership: Organisation.get_membership(org, user),
      component: component
    }
  end
end
