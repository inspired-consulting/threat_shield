defmodule ThreatShieldWeb.Api.OrganisationController do
  use ThreatShieldWeb, :controller

  alias ThreatShield.Owner
  alias ThreatShieldWeb.Api.EntityJSON

  def show(conn, _params) do
    %{user: user, organisation: organisation} = conn.assigns.scope

    json(conn, %{
      data: EntityJSON.organisation(organisation, Owner.options(user, organisation.id))
    })
  end
end
