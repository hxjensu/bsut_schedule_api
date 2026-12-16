# Build native gems without carrying compilers and development headers into
# production. Both stages use the same Ruby/Debian ABI.
FROM ruby:3.4.13-slim-bookworm@sha256:b9ca1b2b1f19a50b4f496c5c3af813151dd03a19ee053c157c4ee569c1e581bb AS build
ENV BUNDLE_WITHOUT=development
WORKDIR /app
RUN rm -rf /var/lib/apt/lists/* \
    && find /etc/apt -type f \( -name '*.list' -o -name '*.sources' \) -exec sed -i -e 's|http://deb.debian.org/|https://deb.debian.org/|g' -e 's|http://security.debian.org/|https://security.debian.org/|g' {} + \
    && apt-get -o APT::Update::Error-Mode=any -o Acquire::Retries=3 update -qq \
    && apt-get install -y --no-install-recommends \
      build-essential git pkg-config libpq-dev libyaml-dev perl cpanminus \
    && rm -rf /var/lib/apt/lists/*
COPY Gemfile Gemfile.lock ./
COPY Image-ExifTool-12.70.tar.gz /tmp/Image-ExifTool-12.70.tar.gz
RUN echo '4cb2522445cc3e3f3bd13904c6aeaeada5fc5a5e2498d7abad2957dcb42caffe  /tmp/Image-ExifTool-12.70.tar.gz' | sha256sum -c - \
    && cpanm --notest --local-lib=/opt/exiftool /tmp/Image-ExifTool-12.70.tar.gz \
    && mkdir -p /opt/exiftool/lib/perl5/File \
    && tar -xzf /tmp/Image-ExifTool-12.70.tar.gz -C /tmp \
    && cp /tmp/Image-ExifTool-12.70/lib/File/RandomAccess.pm /opt/exiftool/lib/perl5/File/RandomAccess.pm \
    && rm -rf /tmp/Image-ExifTool-12.70 \
    && rm -rf /tmp/Image-ExifTool-12.70.tar.gz /root/.cpanm /root/.cache
RUN bundle config set without development && bundle install --jobs 4 --retry 3 && rm -rf /usr/local/bundle/cache
COPY . .

FROM ruby:3.4.13-slim-trixie@sha256:d1495ff8630c2f86d61f9bda1b8951851f90274aa840c7e62e97876f7c4b3130 AS runtime
ENV BUNDLE_WITHOUT=development \
    HANAMI_ENV=production \
    RACK_ENV=production
WORKDIR /app

# These packages are application runtime requirements: libpq for pg, libvips
# for image sanitization, Ghostscript for PDF processing, ClamAV scanning,
# WeasyPrint rendering, PostgreSQL schema dumps and Perl/ExifTool for metadata.
# Debian 13 has not shipped the ClamAV security patch yet. Temporarily pin only
# ClamAV 1.4.7 and its required PCRE2 from sid, then remove the sid source before
# the normal stable security upgrade. Revisit this pin once Trixie has the fix.
RUN printf '%s\n' 'deb http://deb.debian.org/debian sid main' > /etc/apt/sources.list.d/clamav-sid.list \
    && printf '%s\n' \
      'Package: *' \
      'Pin: release n=sid' \
      'Pin-Priority: 50' \
      '' \
      'Package: clamav clamav-base clamav-freshclam libclamav12 libpcre2-8-0' \
      'Pin: release n=sid' \
      'Pin-Priority: 990' > /etc/apt/preferences.d/clamav-sid \
    && rm -rf /var/lib/apt/lists/* \
    && find /etc/apt -type f \( -name '*.list' -o -name '*.sources' \) -exec sed -i -e 's|http://deb.debian.org/|https://deb.debian.org/|g' -e 's|http://security.debian.org/|https://security.debian.org/|g' {} + \
    && apt-get -o APT::Update::Error-Mode=any -o Acquire::Retries=3 update -qq \
    && apt-get install -y --no-install-recommends \
      ca-certificates curl libpq5 postgresql-client libyaml-0-2 libvips42 ghostscript \
      clamav=1.4.7+dfsg-3 clamav-base=1.4.7+dfsg-3 clamav-freshclam=1.4.7+dfsg-3 \
      libclamav12=1.4.7+dfsg-3 libpcre2-8-0=10.49-1 \
      libheif-plugin-x265 libheif-plugin-aomenc \
      fonts-dejavu-core perl python3 python3-venv \
      libcairo2 libgdk-pixbuf-2.0-0 libpango-1.0-0 libpangoft2-1.0-0 \
      shared-mime-info libffi8 \
    && rm -f /etc/apt/sources.list.d/clamav-sid.list /etc/apt/preferences.d/clamav-sid \
    && rm -rf /var/lib/apt/lists/* \
    && find /etc/apt -type f \( -name '*.list' -o -name '*.sources' \) -exec sed -i -e 's|http://deb.debian.org/|https://deb.debian.org/|g' -e 's|http://security.debian.org/|https://security.debian.org/|g' {} + \
    && apt-get -o APT::Update::Error-Mode=any -o Acquire::Retries=3 update -qq \
    && DEBIAN_FRONTEND=noninteractive apt-get upgrade -y --no-install-recommends \
    && rm -rf /var/lib/apt/lists/*
# Debian 13 has not yet backported the FITS/MVG decoder fixes. Both formats
# are outside the media upload contract; deny their modules before processing.
RUN sed -i '/^<\/policymap>$/i\  <policy domain="module" rights="none" pattern="{FITS,MVG}"/>' /etc/ImageMagick-7/policy.xml \
    && python3 -c 'import xml.etree.ElementTree as ET; p=ET.parse("/etc/ImageMagick-7/policy.xml").getroot(); assert list(p)[-1].attrib == {"domain": "module", "rights": "none", "pattern": "{FITS,MVG}"}'
RUN python3 -m venv /opt/weasyprint \
    && /opt/weasyprint/bin/pip install --no-cache-dir --upgrade pip \
    && /opt/weasyprint/bin/pip install --no-cache-dir weasyprint==70.0 pillow==13.0.0 defusedxml==0.7.1 \
    && /opt/weasyprint/bin/pip check \
    && /opt/weasyprint/bin/pip uninstall -y pip setuptools \
    && apt-get purge -y python3-venv python3.13-venv python3-pip-whl python3-setuptools-whl
ENV PATH="/opt/weasyprint/bin:${PATH}"

COPY --from=build /usr/local/bundle /usr/local/bundle
RUN ruby -rfileutils -e 'Gem::Specification.default_stubs.select { |s| s.name == "json" && s.version < Gem::Version.new("2.19.9") }.each { |s| FileUtils.rm_rf(s.full_gem_path); FileUtils.rm_f(s.loaded_from) }' \
    && rm -rf /usr/local/lib/ruby/3.4.0/json.rb /usr/local/lib/ruby/3.4.0/json \
    && printf '%s\n' 'require "bundler/setup"' 'require "json"' > /usr/local/lib/ruby/3.4.0/json.rb
COPY --from=build /opt/exiftool/ /opt/exiftool/
ENV PERL5LIB=/opt/exiftool/lib/perl5
RUN ln -s /opt/exiftool/bin/exiftool /usr/local/bin/exiftool
COPY --from=build /app /app
RUN mkdir -p /app/tmp && chown 65532:65532 /app/tmp
ENV HOME=/tmp
EXPOSE 2300
CMD ["bundle", "exec", "puma", "-C", "config/puma.rb"]
USER 65532:65532
