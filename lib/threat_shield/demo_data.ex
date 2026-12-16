defmodule ThreatShield.DemoData do
  @moduledoc """
  Creates an organisation with invented example data, and a user for each role.

  It is meant for test environments, where no emails are sent: the users are confirmed
  already. All users have the same password. See `docs/specs/demo-data.md`.
  """

  import Ecto.Query, only: [from: 2]

  alias ThreatShield.Accounts
  alias ThreatShield.Accounts.{Membership, Organisation, User}
  alias ThreatShield.{Assets, Mitigations, Organisations, Risks, Components, Threats}
  alias ThreatShield.Mitigations.Mitigation
  alias ThreatShield.Repo

  @users [
    owner: %{email: "owner@demo.example.com", first_name: "Olivia", last_name: "Owner"},
    editor: %{email: "editor@demo.example.com", first_name: "Emil", last_name: "Editor"},
    viewer: %{email: "viewer@demo.example.com", first_name: "Vera", last_name: "Viewer"}
  ]

  # Any constant number. It only has to differ from other advisory locks of the app.
  @lock 7_301_200

  @organisation %{
    name: "Demo Outdoor Shop",
    location: "DE",
    attributes: %{"Industry" => "retail", "Size" => "medium"}
  }

  # In the order of creation: a parent comes before its parts.
  @components [
    shop:
      {nil,
       %{
         name: "Web shop",
         description: "Customers browse products, place orders, and pay online.",
         kind: :software,
         stereotype: :subsystem,
         attributes: %{
           "Application type" => "online shop",
           "Audience" => "customers",
           "Database" => "PostgreSQL"
         }
       }},
    storefront:
      {:shop,
       %{
         name: "Storefront",
         description: "The pages that customers see, with search, cart, and checkout.",
         kind: :software,
         stereotype: :service
       }},
    payment:
      {:shop,
       %{
         name: "Payment service",
         description: "Sends payments to the payment provider and stores the result.",
         kind: :software,
         stereotype: :service
       }},
    shop_server:
      {:shop,
       %{
         name: "Shop server",
         description: "A rented server that runs the web shop and its database.",
         kind: :hardware,
         stereotype: :server
       }},
    warehouse:
      {nil,
       %{
         name: "Warehouse management",
         description: "Employees manage the stock and the shipping of orders.",
         kind: :software,
         stereotype: :subsystem,
         attributes: %{"Application type" => "information system", "Audience" => "employees"}
       }},
    scanners:
      {:warehouse,
       %{
         name: "Barcode scanners",
         description: "Hand-held devices that book goods in and out.",
         kind: :hardware,
         stereotype: :client_device
       }},
    firewall:
      {nil,
       %{
         name: "Firewall",
         description: "Connects the office and the warehouse to the internet.",
         kind: :appliance
       }}
  ]

  @assets %{
    customers:
      {[:storefront, :payment, :shop_server],
       %{
         name: "Customer data",
         description: "Names, addresses, and order history of all customers.",
         confidentiality: 5,
         integrity: 4,
         availability: 3,
         classification: :strictly_confidential,
         owner: :editor,
         last_review: ~D[2026-09-01],
         next_review: ~D[2027-03-01]
       }},
    catalogue:
      {[:storefront, :shop_server],
       %{
         name: "Product catalogue",
         description: "Descriptions, pictures, and prices of all products.",
         confidentiality: 1,
         integrity: 4,
         availability: 3,
         classification: :public,
         owner_text: "Marketing"
       }},
    stock:
      {[:warehouse, :scanners],
       %{
         name: "Stock data",
         description: "Number and place of each product in the warehouse.",
         confidentiality: 2,
         integrity: 4,
         availability: 4,
         classification: :internal,
         owner_text: "Warehouse manager",
         last_review: ~D[2025-06-01],
         next_review: ~D[2026-06-01]
       }},
    contracts:
      {[],
       %{
         name: "Supplier contracts",
         description: "Contracts with purchase prices. They are kept on the file server.",
         confidentiality: 4,
         integrity: 3,
         availability: 2,
         classification: :confidential
       }}
  }

  # {components, assets, threat, risks}, and each risk as {risk, mitigations}
  @threats [
    {[:storefront], [:customers],
     %{
       name: "SQL injection",
       description: "An attacker reads or changes data with manipulated input in the search."
     },
     [
       {%{
          name: "Theft of customer data",
          description: "The customer data is stolen and offered for sale.",
          likelihood: 2,
          impact: 5,
          target_likelihood: 1,
          target_impact: 5,
          rating_reason:
            "The search is public, but the shop uses a framework with safe defaults.",
          treatment: :reduce,
          status: :in_treatment,
          cost_per_event: 500_000,
          events_per_year: 0.2,
          owner: :editor,
          last_review: ~D[2026-10-01],
          next_review: ~D[2027-04-01]
        },
        [
          %{
            name: "Use parameterised queries",
            description: "Check all database queries and replace those that are built from text.",
            status: :implemented,
            implementation_date: ~D[2026-09-15]
          },
          %{
            name: "Yearly penetration test",
            description: "An external company tests the web shop, also the login.",
            status: :open,
            due_date: ~D[2027-03-31],
            owner: :editor
          }
        ]}
     ]},
    {[:storefront], [],
     %{
       name: "Stolen passwords",
       description: "Customers use the same password elsewhere, and attackers try it here."
     },
     [
       {%{
          name: "Orders in the name of customers",
          description: "Attackers order goods with the stored payment data.",
          likelihood: 2,
          impact: 2,
          target_likelihood: 2,
          target_impact: 2,
          treatment: :reduce,
          status: :closed,
          cost_per_event: 2_000,
          events_per_year: 12.0,
          owner_text: "Head of customer service"
        },
        [
          {:link, "Yearly penetration test"},
          %{
            name: "Limit login attempts",
            description: "Block an account for some minutes after several wrong passwords.",
            status: :verified,
            implementation_date: ~D[2026-06-01],
            verification_date: ~D[2026-06-20],
            verification_method: "Automated test",
            verification_result: "Login is blocked after five attempts."
          }
        ]}
     ]},
    {[:warehouse, :shop_server], [:stock, :customers],
     %{
       name: "Ransomware",
       description: "Malware encrypts the data of the warehouse management."
     },
     [
       {%{
          name: "No shipping for several days",
          description: "Orders cannot be packed until the systems are restored.",
          likelihood: 3,
          impact: 4,
          target_likelihood: 3,
          target_impact: 2,
          rating_reason: "Ransomware attacks on small retailers are common.",
          treatment: :reduce,
          status: :assessed,
          cost_per_event: 120_000,
          events_per_year: 0.5,
          owner_text: "IT service provider",
          next_review: ~D[2026-11-01]
        },
        [
          %{
            name: "Offline backup",
            description: "Keep a daily copy of the data without a connection to the network.",
            status: :in_progress,
            due_date: ~D[2026-11-30],
            owner_text: "IT service provider"
          }
        ]},
       {%{
          name: "Wrong stock after the restore",
          description: "The backup is older than the last changes, so the numbers are wrong.",
          likelihood: 3,
          impact: 2,
          target_likelihood: 3,
          target_impact: 2,
          treatment: :accept,
          status: :assessed,
          acceptance: %{
            acceptance_reason:
              "The stock is counted again after a restore. A restore is rare, and the count takes one day.",
            accepted_until: ~D[2027-12-31]
          },
          cost_per_event: 8_000,
          events_per_year: 0.5,
          owner: :owner
        }, []}
     ]},
    {[], [:contracts],
     %{
       name: "Lost laptop",
       description: "An employee loses a laptop with documents of the company."
     },
     [
       {%{
          name: "Competitors learn the purchase prices",
          description: "The contracts on the laptop become known to competitors.",
          status: :identified
        }, []}
     ]},
    {[], [],
     %{
       name: "Phishing",
       description: "Employees enter their password on a fake login page."
     }, []}
  ]

  def emails(), do: Enum.map(@users, fn {_role, user} -> user.email end)

  @doc """
  Creates the users and the organisation. Does nothing if the demo owner has an organisation.

  Returns `{:ok, :created}`, `{:ok, :exists}`, or `{:error, message}`.
  """
  def create(password) when is_binary(password) do
    Repo.transaction(
      fn ->
        # Two instances of the app can start at the same time.
        Repo.query!("SELECT pg_advisory_xact_lock($1)", [@lock])

        if exists?() do
          :exists
        else
          password |> create_users() |> create_organisation()
          :created
        end
      end,
      timeout: 60_000
    )
  end

  defp exists?() do
    Repo.exists?(
      from m in Membership,
        join: u in User,
        on: u.id == m.user_id,
        where: u.email == ^@users[:owner].email
    )
  end

  defp create_users(password) do
    for {role, attrs} <- @users, do: {role, find_or_create_user(attrs, password)}
  end

  # The users still exist when the demo organisation was deleted. Anybody can register such an
  # address, so an existing user must have the demo password.
  defp find_or_create_user(%{email: email} = attrs, password) do
    cond do
      user = Accounts.get_user_by_email_and_password(email, password) ->
        confirm(user)

      Accounts.get_user_by_email(email) ->
        Repo.rollback("#{email} exists already with another password")

      true ->
        case Accounts.register_user(Map.put(attrs, :password, password)) do
          {:ok, user} -> confirm(user)
          {:error, changeset} -> Repo.rollback("#{email}: #{inspect(changeset.errors)}")
        end
    end
  end

  defp confirm(user), do: user |> User.confirm_changeset() |> Repo.update!()

  defp create_organisation(users) do
    owner = users[:owner]

    {:ok, %Organisation{} = organisation} =
      Organisations.create_organisation(@organisation, owner)

    members =
      Map.new([:editor, :viewer], fn role ->
        {role,
         Repo.insert!(%Membership{organisation: organisation, user: users[role], role: role})}
      end)
      |> Map.put(:owner, Repo.get_by!(Membership, organisation_id: organisation.id, role: :owner))

    components =
      Enum.reduce(@components, %{}, fn {name, {parent, attrs}}, ids ->
        attrs = Map.put(attrs, :parent_id, ids[parent])
        {:ok, component} = Components.create_component(owner, organisation, attrs, auto_key: true)
        Map.put(ids, name, component.id)
      end)

    assets =
      Map.new(@assets, fn {name, {linked, attrs}} ->
        {owner_role, attrs} = Map.pop(attrs, :owner)

        attrs =
          attrs
          |> Map.put(:component_ids, Enum.map(linked, &components[&1]))
          |> Map.put(:owner_member_id, if(owner_role, do: members[owner_role].id))

        {:ok, asset} = Assets.create_asset(owner, organisation, attrs, auto_key: true)
        {name, asset.id}
      end)

    Enum.reduce(@threats, %{}, fn {linked_components, linked_assets, attrs, risks}, mitigations ->
      attrs =
        Map.merge(attrs, %{
          component_ids: Enum.map(linked_components, &components[&1]),
          asset_ids: Enum.map(linked_assets, &assets[&1])
        })

      {:ok, threat} = Threats.create_threat(owner, organisation, attrs, auto_key: true)
      create_risks(owner, organisation, threat, risks, members, mitigations)
    end)
  end

  # Returns the mitigations by name, so that a later risk can link an existing one with
  # `{:link, name}`.
  defp create_risks(owner, organisation, threat, risks, members, mitigations_by_name) do
    Enum.reduce(risks, mitigations_by_name, fn {attrs, mitigations}, by_name ->
      {acceptance, attrs} = Map.pop(attrs, :acceptance)

      {:ok, risk} =
        Risks.create_risk(owner, threat.id, with_owner(attrs, members), auto_key: true)

      if acceptance, do: {:ok, _} = Risks.accept_risk(owner, risk, acceptance)

      Enum.reduce(mitigations, by_name, fn
        {:link, name}, by_name ->
          %Mitigation{} = mitigation = by_name[name]
          ids = [risk.id | Enum.map(mitigation.risks, & &1.id)]
          {:ok, mitigation} = Mitigations.update_mitigation(owner, mitigation, %{risk_ids: ids})
          Map.put(by_name, name, mitigation)

        attrs, by_name ->
          attrs = attrs |> with_owner(members) |> Map.put(:risk_ids, [risk.id])

          {:ok, mitigation} =
            Mitigations.create_mitigation(owner, organisation, attrs, auto_key: true)

          Map.put(by_name, attrs.name, mitigation)
      end)
    end)
  end

  # Replaces `owner: role` with the id of the membership.
  defp with_owner(attrs, members) do
    {role, attrs} = Map.pop(attrs, :owner)
    Map.put(attrs, :owner_member_id, if(role, do: members[role].id))
  end
end
