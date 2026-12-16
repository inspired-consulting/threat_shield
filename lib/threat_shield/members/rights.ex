defmodule ThreatShield.Members.Rights do
  alias ThreatShield.Accounts.{Membership}

  @rights %{
    :invite_new_members => [:owner],
    :delete_member => [:owner],
    :edit_membership => [:owner],
    :delete_organisation => [:owner],
    :edit_organisation => [:owner, :editor],
    :edit_risk_scale => [:owner],
    :accept_risk => [:owner],
    :create_component => [:owner, :editor],
    :edit_component => [:owner, :editor],
    :delete_component => [:owner, :editor],
    :create_asset => [:owner, :editor],
    :edit_asset => [:owner, :editor],
    :delete_asset => [:owner, :editor],
    :create_mitigation => [:owner, :editor],
    :edit_mitigation => [:owner, :editor],
    :delete_mitigation => [:owner, :editor],
    :create_threat => [:owner, :editor],
    :edit_threat => [:owner, :editor],
    :delete_threat => [:owner, :editor],
    :create_risk => [:owner, :editor],
    :edit_risk => [:owner, :editor],
    :delete_risk => [:owner, :editor],
    :use_ai => [:owner, :editor]
  }

  def get_authorised_roles(right) do
    Map.get(@rights, right, [])
  end

  def may(right, %Membership{role: role}) do
    role in get_authorised_roles(right)
  end

  @doc """
  Checks a right for a membership, or for the membership of a scope.
  Without a membership, nothing is allowed.
  """
  def may?(%Membership{} = membership, right), do: may(right, membership)
  def may?(%{membership: membership}, right), do: may?(membership, right)
  def may?(nil, _right), do: false
end
