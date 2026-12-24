FROM tomcat:9.0.125-jre17-temurin-jammy

LABEL org.opencontainers.image.title="Taxi Booking"
LABEL org.opencontainers.image.description="Legacy Java EE Taxi Booking web application"

# Install only the utility required by the container health check and create
# a dedicated unprivileged application identity.
RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends curl; \
    rm -rf /var/lib/apt/lists/*; \
    groupadd --gid 10001 taxiapp; \
    useradd --uid 10001 --gid 10001 --home-dir /usr/local/tomcat \
      --no-create-home --shell /usr/sbin/nologin taxiapp

# Copy the WAR with ownership assigned to the dedicated runtime identity.
COPY --chown=10001:10001 ./taxi-booking/target/taxi-booking-1.0.1.war /usr/local/tomcat/webapps/

# Disable automatic WAR expansion/deployment and grant write access only to
# the Tomcat directories required at runtime.
RUN set -eux; \
    sed -i 's/unpackWARs="true" autoDeploy="true"/unpackWARs="false" autoDeploy="false"/' /usr/local/tomcat/conf/server.xml; \
    mkdir -p /usr/local/tomcat/conf/Catalina/localhost; \
    chown -R 10001:10001 \
      /usr/local/tomcat/webapps \
      /usr/local/tomcat/logs \
      /usr/local/tomcat/temp \
      /usr/local/tomcat/work \
      /usr/local/tomcat/conf/Catalina

ENV HOME=/usr/local/tomcat

# Run Tomcat without root privileges.
USER 10001:10001

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=5s --start-period=60s --retries=3 \
    CMD curl -fsS http://127.0.0.1:8080/taxi-booking-1.0.1/ || exit 1

CMD ["catalina.sh", "run"]
