// Job DSL for the Lightwell demo, applied by Configuration as Code on every start.
def owner = System.getenv('GITHUB_OWNER')
def appRepo = 'lightwell-demo-payments-jenkins'

// The platform's job: started by hand (or on a schedule in production), opens the Lightwell pull request.
pipelineJob('lightwell-remediate') {
  description('Scans an app on GitHub against the Lightwell catalog and opens a pull request that moves it to Lightwell builds.')
  parameters {
    stringParam('TARGET_REPO', "${owner}/${appRepo}", 'GitHub repo of the app (owner/name).')
    booleanParam('DRY_RUN', false, 'Scan and report only: no push, no pull request.')
  }
  logRotator { numToKeep(20) }
  definition {
    cps {
      script(new File('/opt/lightwell/lightwell-remediate.Jenkinsfile').text)
      sandbox(true)
    }
  }
}

// The app team's CI: builds main and every pull request with the app's Jenkinsfile, and reports
// jenkins/mvn-verify to GitHub. It polls GitHub every minute, so no webhook reaches the laptop.
multibranchPipelineJob('payments-service') {
  displayName('payments-service')
  description("Builds ${owner}/${appRepo}: main and pull requests (Jenkinsfile in the repo).")
  branchSources {
    branchSource {
      source {
        github {
          id('payments-service')
          repoOwner(owner)
          repository(appRepo)
          repositoryUrl("https://github.com/${owner}/${appRepo}")
          configuredByUrl(false)
          credentialsId('github-scan')
          traits {
            gitHubBranchDiscovery { strategyId(1) }       // branches, except those also filed as pull requests
            gitHubPullRequestDiscovery { strategyId(2) }  // the pull request head, as GitHub shows it
            notificationContextTrait {
              contextLabel('jenkins/mvn-verify')
              typeSuffix(false)
            }
          }
        }
      }
    }
  }
  triggers {
    periodicFolderTrigger { interval('1m') }
  }
  orphanedItemStrategy {
    discardOldItems { numToKeep(10) }
  }
}
