# search-api-v2
API and synchronisation worker for general site search on GOV.UK.

This application powers the new site search for GOV.UK using Google Cloud Platform (GCP)'s [Agent
Search][agent-search-docs] ("Discovery Engine") product as its underlying search engine. It provides
three core pieces of functionality:
- An API that is "minimally compatible" with the existing `search-api` REST interface to the extent
  necessary to power the ["site search" (`/search/all`) finder][search-all-finder].
- An [autocomplete function](docs/search_autocomplete.md) that provides our users with helpful suggestions to complete their query as they type in search fields.
- A synchonisation worker that receives content updates from the Publishing API message queue and
  updates the Discovery Engine dataset accordingly.

## Local development
The official way of running this application locally is through [GOV.UK Docker][govuk-docker], where
a project is defined for it. Because this application is deeply integrated with a SaaS product, you
will have to have access to a GCP Discovery Engine engine to be able to do anything more meaningful
than running the test suite. `govuk-docker` will do this for you by configuring the environment to
point to integration. If you want to run the application without GOV.UK Docker, you can reference
the required [environment variables][env] from there.

You can run the application from within the `govuk-docker` repository directory as follows:

### Building search-api-v2
```bash
make search-api-v2
```

### Running search-api-v2

#### Prerequisites

1. You must be a member of the integration gcp access google group: govuk-gcp-access-integration@digital.cabinet-office.gov.uk
2. You will need the email address of the custom search-api-v2 integration service account. This is the service account used by Search API v2 running in integration to authenticate its requests to Discovery Engine.

The email address can be found under *IAM and admin > Service Accounts* in the __Search API V2 Integration__ project at https://console.cloud.google.com.

Note: There are two similarly named service accounts. Make sure to select the account used to provide access to the search-api-v2 Rails app and document sync worker.

```bash
gcloud auth application-default login --impersonate-service-account <search-api-v2 service account email address>
govuk-docker up -d search-api-v2-app
```

### Running tests

```bash
govuk-docker run search-api-v2-lite bundle exec rake
```

### Running document sync

Running the document sync worker locally requires setting up of rabbitmq. The `document-sync-worker` stack
exists to do this conveniently and can be run as follows:

```bash
govuk-docker run search-api-v2-document-sync-worker bundle exec rake document_sync_worker:run
```

### Scheduled datastore synchronisation

The [`sync-v2-datastore` Helm chart](https://github.com/alphagov/govuk-helm-charts/tree/main/charts/sync-v2-datastore)
performs a complete rebuild of the Discovery Engine datastore in staging and integration. It:

1. Purges all documents from the datastore using Search API V2's `documents:purge_all` task.
2. Runs Publishing API's `queue:requeue_all_the_published_things[bulk.search_api_v2_sync]`
   task, which puts all published content onto the `search_api_v2_published_documents` queue.
3. The `search-api-v2` document sync workers consume that queue and synchronise documents in the datastore.

The schedule is weekly in both environments:

| Environment | Schedule |
| --- | --- |
| [Staging Helm configuration](https://github.com/alphagov/govuk-helm-charts/blob/main/charts/app-config/values-staging.yaml) | Monday at 03:00 Europe/London |
| [Integration Helm configuration](https://github.com/alphagov/govuk-helm-charts/blob/main/charts/app-config/values-integration.yaml) | Tuesday at 03:00 Europe/London |

The data in the Publishing API on staging is synced from the production database overnight. The staging
rebuild therefore runs against the previous day's Publishing API data. In integration, the Publishing API
is synced weekly on Monday and the datastore sync runs the day after against the data refreshed on Monday.
The datastore can consequently contain slightly old data while the rebuild is catching up.

### Running other rake tasks

Other rake tasks require connecting to the integration environment.
The `task-runner` stack has been created to do this with minimal dependencies and can be run as follows:

```bash
govuk-docker run search-api-v2-task-runner bundle exec rake [relevant-rake-task]
```

Alternatively, you can run the `lite` stack, setting additional environment variables to point to integration:

```bash
govuk-docker run search-api-v2-lite env GOOGLE_CLOUD_PROJECT_ID="780375417592" DISCOVERY_ENGINE_DEFAULT_COLLECTION_NAME="projects/780375417592/locations/global/collections/default_collection" DISCOVERY_ENGINE_DEFAULT_LOCATION_NAME="projects/780375417592/locations/global" bundle exec rake [relevant-rake-task]`
```

Note that when rake tasks are run locally, no metrics will be pushed to Prometheus. This is because the
Prometheus push gateway is local to the cluster in integration, staging or production. If you need metrics
to be pushed to Prometheus, run the task in the relevant cluster.

## Design goals and `search-api-v2` vs `search-api`
Our primary product goal was to improve the quality of search results for the majority of GOV.UK
users.

The existing search powers a significant number of use cases within GOV.UK, including numerous
user-facing "finder" pages handled by [Finder Frontend][finder-frontend] (among them the
`/search/all` finder that handles _the_ main search page which we usually refer to as "site
search"), but also acts as a very general "everything but the kitchen sink" API for retrieving
content by a set of criteria.

We established that attempting to migrate all of these use cases with over a decade of accumulated
logic and edge cases would distract us from our primary goal and be a poor fit for a next-generation
search product anyway (the overwhelming majority of non-"site search" queries being trivial content
retrieval filtered by certain attributes that could be handled by a relational database).

We therefore made a tactical decision to focus on "site search" only and find the minimal subset of
the existing API contract that is necessary to render search results in this context, and update
[Finder Frontend][finder-frontend] to call our new application if and only if the user is using the
general "site search" finder.

Nothing in this application precludes more use cases being migrated to it in the future, but for the
time being, it is intentionally not a complete replacement for [Search API][search-api] (despite the
"v2" name).

See [Search API compatibility](docs/search_api_compatibility.md) for more information about our
compatibility design choices.

## "Agent Search" vs "Discovery Engine"
The marketing name of the search product we use (_Google Cloud Agent Search_) has
undergone several changes since this application was first developed, and some concepts have
different naming in the Google Cloud Platform UI compared to the actual underlying APIs.

We prefer to use the more stable API naming (_Discovery Engine_, _engine_ instead
of _app_, etc.) throughout the codebase and documentation to avoid having to rename things as the
product reached general availability, but you may see the terms "Agent Search" as well
as some other marketing terms used in some project artefacts.

## Related projects
- [`govuk-infrastructure`][govuk-infrastructure]: Provisions infrastructure for Discovery Engine, see [gcp-search-api-v2][govuk-infrastructure-gcp-search-api-v2] and [search-api-v2][govuk-infrastructure-search-api-v2] terraform deployment folders
- [`finder-frontend`][finder-frontend]: Displays results from this application's API depending on
  the "finder" in use and some other conditions
- [`search-api`][search-api]: The original Search API, a subset of which this application's API
  replicates
- [`search-api-v2-beta-features`][search-api-v2-beta-features]: Runs evaluations for site-search. Also used to experiment with Google Discovery Engine beta features.
- [`search-api-v2-dataform`][search-api-v2-dataform]: Hosts data pipelines that process and transform GA4 user data into judgement lists for Discovery Engine evaluation, and for ingestion into Discovery Engine for continuous training of the search engine.

[agent-search-docs]: https://cloud.google.com/generative-ai-app-builder/docs/introduction
[search-all-finder]: https://www.gov.uk/search/all
[govuk-docker]: https://github.com/alphagov/govuk-docker
[env]: https://github.com/alphagov/govuk-docker/blob/main/projects/search-api-v2/docker-compose.yml
[finder-frontend]: https://github.com/alphagov/finder-frontend
[search-api]: https://github.com/alphagov/search-api
[search-api-v2-beta-features]: https://github.com/alphagov/search-api-v2-beta-features
[govuk-infrastructure]: https://github.com/alphagov/govuk-infrastructure
[govuk-infrastructure-gcp-search-api-v2]: https://github.com/alphagov/govuk-infrastructure/tree/main/terraform/deployments/gcp-search-api-v2
[govuk-infrastructure-search-api-v2]: https://github.com/alphagov/govuk-infrastructure/tree/main/terraform/deployments/search-api-v2
[search-api-v2-dataform]: https://github.com/alphagov/search-api-v2-dataform
