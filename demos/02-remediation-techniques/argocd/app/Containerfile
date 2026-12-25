# Runtime image for payments-service, built by the build-and-deploy pipeline after mvn package.
# The base image's run-java.sh starts JAVA_APP_JAR as the random non-root user OpenShift assigns.
FROM registry.access.redhat.com/ubi9/openjdk-17-runtime:1.22
ENV JAVA_APP_JAR=/deployments/payments-service.jar PORT=8080
COPY target/payments-service.jar /deployments/payments-service.jar
EXPOSE 8080
