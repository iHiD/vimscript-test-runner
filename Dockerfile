FROM alpine:3.24.4@sha256:f59abe656b692d901e184be3445e084786602108599d2a51d229c0f5a48c71bf

ARG VADER_REV=429b669e6158be3a9fc110799607c232e6ed8e29
ARG VIMLPARSER_REV=215be72c80a9ca7cb6dd0e8aa78282ad74d95918

RUN apk add --no-cache bash git jq vim \
    && git clone --revision="$VADER_REV" --depth=1 https://github.com/junegunn/vader.vim.git /opt/vader.vim \
    && rm -rf /opt/vader.vim/.git \
    && git clone --revision="$VIMLPARSER_REV" --depth=1 https://github.com/vim-jp/vim-vimlparser.git /opt/vim-vimlparser \
    && rm -rf /opt/vim-vimlparser/.git

COPY . /opt/test-runner
WORKDIR /opt/test-runner

ENTRYPOINT ["/opt/test-runner/bin/run.sh"]
