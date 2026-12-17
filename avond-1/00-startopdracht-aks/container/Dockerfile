# Basis-image: nginx die NIET als root draait en op poort 8080 luistert
FROM nginxinc/nginx-unprivileged:1.27-alpine

# Onze eigen pagina in het image zetten
COPY index.html /usr/share/nginx/html/index.html

# Documentatie: deze container luistert op poort 8080
EXPOSE 8080
