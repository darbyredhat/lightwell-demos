// lightwell-remediate: the platform's Lightwell job in Jenkins.
// Scans an app on GitHub against the Lightwell catalog with the same scripts as the GitHub plugin and Tekton
// demos, pushes the version bumps to lightwell/remediations, and opens or updates the pull request.
// The job and its parameters (TARGET_REPO, DRY_RUN) are defined in container/jobs.groovy; the scripts are
// baked into the image under /opt/lightwell (start.sh rebuilds it after changes).
pipeline {
  agent any
  options {
    timestamps()
    disableConcurrentBuilds()
    timeout(time: 10, unit: 'MINUTES')
  }
  stages {
    stage('Fetch app') {
      steps {
        sh '/opt/lightwell/scripts/fetch-app.sh'
      }
    }
    stage('Scan') {
      steps {
        sh '/opt/lightwell/scripts/scan.sh'
      }
    }
    stage('Push branch') {
      when { expression { params.DRY_RUN != true && readFile('out/match-count.txt').trim() != '0' } }
      steps {
        withCredentials([string(credentialsId: 'github-token', variable: 'GITHUB_TOKEN')]) {
          sh '/opt/lightwell/scripts/push-branch.sh'
        }
      }
    }
    stage('Open pull request') {
      when { expression { fileExists('out/pushed') } }
      steps {
        withCredentials([string(credentialsId: 'github-token', variable: 'GITHUB_TOKEN')]) {
          sh 'python3 /opt/lightwell/scripts/open_pr.py'
        }
      }
    }
    // Tells the app's CI job to scan now, as a GitHub webhook would, so the check starts without
    // waiting for the next poll. Only for the demo app, whose CI job is payments-service.
    stage('Notify CI') {
      when { expression { fileExists('out/pushed') && params.TARGET_REPO.endsWith('/lightwell-demo-payments-jenkins') } }
      steps {
        build job: 'payments-service', wait: false
      }
    }
  }
}
