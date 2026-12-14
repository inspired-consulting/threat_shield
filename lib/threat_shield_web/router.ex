defmodule ThreatShieldWeb.Router do
  use ThreatShieldWeb, :router

  import ThreatShieldWeb.Api.Auth
  import ThreatShieldWeb.Mcp.McpController, only: [check_origin: 2]
  import ThreatShieldWeb.UserAuth

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {ThreatShieldWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :fetch_current_user
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  pipeline :api_docs do
    plug :accepts, ["html"]
  end

  pipeline :api_token do
    plug :authenticate
    plug :limit_requests
    plug :check_write_access
    plug :require_json_object
  end

  # The tools check the write access, because all MCP requests use POST.
  pipeline :mcp do
    plug :check_origin
    plug :authenticate
    plug :limit_requests
    plug :require_json_object
  end

  scope "/", ThreatShieldWeb do
    pipe_through :browser

    get "/", WelcomeController, :home
  end

  ## REST API

  scope "/api/docs", ThreatShieldWeb.Api do
    pipe_through :api_docs

    get "/", DocsController, :show
  end

  scope "/api/v1", ThreatShieldWeb.Api do
    pipe_through :api

    get "/openapi.json", OpenApiController, :show
  end

  scope "/api/v1", ThreatShieldWeb.Api do
    pipe_through [:api, :api_token]

    get "/organisation", OrganisationController, :show

    for {path, kind} <- [
          {"/components", :component},
          {"/assets", :asset},
          {"/threats", :threat},
          {"/risks", :risk},
          {"/mitigations", :mitigation}
        ] do
      get path, EntityController, :index, assigns: %{kind: kind}
      post path, EntityController, :create, assigns: %{kind: kind}
      get path <> "/:id", EntityController, :show, assigns: %{kind: kind}
      patch path <> "/:id", EntityController, :update, assigns: %{kind: kind}
    end

    match :*, "/*path", UnknownPathController, :show
  end

  ## MCP endpoint

  scope "/api/mcp", ThreatShieldWeb.Mcp do
    get "/", McpController, :method_not_allowed
    delete "/", McpController, :method_not_allowed

    pipe_through :mcp
    post "/", McpController, :handle
  end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:threat_shield, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard",
        metrics: ThreatShieldWeb.Telemetry,
        ecto_repos: [ThreatShield.Repo]

      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end

  ## Authentication routes

  scope "/", ThreatShieldWeb do
    pipe_through [:browser, :redirect_if_user_is_authenticated]

    live_session :redirect_if_user_is_authenticated,
      on_mount: [{ThreatShieldWeb.UserAuth, :redirect_if_user_is_authenticated}] do
      live "/users/register", UserRegistrationLive, :new
      live "/users/log_in", UserLoginLive, :new
      live "/users/reset_password", UserForgotPasswordLive, :new
      live "/users/reset_password/:token", UserResetPasswordLive, :edit
      live "/join/:token", MembersLive.Join, :join
    end

    post "/users/log_in", UserSessionController, :create
  end

  scope "/", ThreatShieldWeb do
    pipe_through [:browser, :require_authenticated_user]

    get "/exports/excel", ExportController, :export_to_excel

    live_session :require_authenticated_user,
      on_mount: [{ThreatShieldWeb.UserAuth, :ensure_authenticated}] do
      live "/users/settings", UserSettingsLive, :edit
      live "/users/settings/confirm_email/:token", UserSettingsLive, :confirm_email
      live "/users/api-tokens", ApiTokensLive.Index, :index

      live "/organisations", OrganisationLive.MyOrganisations, :index
      live "/organisations/new", OrganisationLive.MyOrganisations, :new
      live "/organisations/:org_id", OrganisationLive.OrganisationDetails, :show
      live "/organisations/:org_id/edit", OrganisationLive.OrganisationDetails, :edit_organisation

      live "/organisations/:org_id/members", MembersLive.Index, :index
      live "/organisations/:org_id/members/new", MembersLive.Index, :new_invite

      live "/organisations/:org_id/risk-board", RiskLive.RiskBoard, :show

      # Components

      live "/organisations/:org_id/components/:component_id",
           ComponentLive.ComponentDetails,
           :show

      live "/organisations/:org_id/components/:component_id/edit",
           ComponentLive.ComponentDetails,
           :edit_component

      live "/organisations/:org_id/components/:component_id/show/edit",
           ComponentLive.ComponentDetails,
           :edit

      # Assets

      live "/organisations/:org_id/components/:component_id/assets/:asset_id",
           AssetLive.AssetDetails,
           :show

      live "/organisations/:org_id/components/:component_id/assets/:asset_id/show/edit",
           AssetLive.AssetDetails,
           :edit

      live "/organisations/:org_id/assets/:asset_id", AssetLive.AssetDetails, :show
      live "/organisations/:org_id/assets/:asset_id/show/edit", AssetLive.AssetDetails, :edit

      # Threats

      live "/organisations/:org_id/components/:component_id/threats/:threat_id/risks/new",
           ThreatLive.ThreatDetails,
           :new_risk

      live "/organisations/:org_id/components/:component_id/assets/:asset_id/threats/:threat_id",
           ThreatLive.ThreatDetails,
           :show

      live "/organisations/:org_id/assets/:asset_id/threats/:threat_id",
           ThreatLive.ThreatDetails,
           :show

      live "/organisations/:org_id/components/:component_id/threats/:threat_id",
           ThreatLive.ThreatDetails,
           :show

      live "/organisations/:org_id/components/:component_id/threats/:threat_id/edit",
           ThreatLive.ThreatDetails,
           :edit_threat

      live "/organisations/:org_id/threats/:threat_id/edit",
           ThreatLive.ThreatDetails,
           :edit_threat

      live "/organisations/:org_id/threats/:threat_id", ThreatLive.ThreatDetails, :show

      live "/organisations/:org_id/threats/:threat_id/show/edit",
           ThreatLive.ThreatDetails,
           :edit

      # Risks

      live "/organisations/:org_id/threats/:threat_id/risks/new",
           ThreatLive.ThreatDetails,
           :new_risk

      live "/organisations/:org_id/threats/:threat_id/risks/:risk_id", RiskLive.RiskDetails, :show

      live "/organisations/:org_id/threats/:threat_id/risks/:risk_id/edit",
           RiskLive.RiskDetails,
           :edit_risk

      live "/organisations/:org_id/components/:component_id/threats/:threat_id/risks/:risk_id",
           RiskLive.RiskDetails,
           :show

      live "/organisations/:org_id/components/:component_id/threats/:threat_id/risks/:risk_id/edit",
           RiskLive.RiskDetails,
           :edit_risk

      live "/organisations/:org_id/components/:component_id/threats/:threat_id/risks/:risk_id/mitigations/new",
           RiskLive.RiskDetails,
           :new_mitigation

      live "/organisations/:org_id/threats/:threat_id/risks/:risk_id/mitigations/new",
           RiskLive.RiskDetails,
           :new_mitigation

      # Mitigations

      live "/organisations/:org_id/components/:component_id/threats/:threat_id/risks/:risk_id/mitigations/:mitigation_id",
           MitigationLive.MitigationDetails,
           :show

      live "/organisations/:org_id/threats/:threat_id/risks/:risk_id/mitigations/:mitigation_id",
           MitigationLive.MitigationDetails,
           :show

      live "/organisations/:org_id/components/:component_id/threats/:threat_id/risks/:risk_id/mitigations/:mitigation_id/edit",
           MitigationLive.MitigationDetails,
           :edit_mitigation

      live "/organisations/:org_id/threats/:threat_id/risks/:risk_id/mitigations/:mitigation_id/edit",
           MitigationLive.MitigationDetails,
           :edit_mitigation
    end

    live_session :platform_admin,
      on_mount: [{ThreatShieldWeb.UserAuth, :ensure_platform_admin}],
      layout: {ThreatShieldWeb.Layouts, :admin} do
      live "/platform-administration/organisations", AdminLive.OrganisationsManagement, :index
    end
  end

  scope "/", ThreatShieldWeb do
    pipe_through [:browser]

    delete "/users/log_out", UserSessionController, :delete

    live_session :current_user,
      on_mount: [{ThreatShieldWeb.UserAuth, :mount_current_user}] do
      live "/users/confirm/:token", UserConfirmationLive, :edit
      live "/users/confirm", UserConfirmationInstructionsLive, :new
    end
  end
end
