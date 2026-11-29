"""Capa de servicios: reglas de negocio y acceso a la base de datos.

Los routers (capa HTTP) reciben la petición, llaman a estas funciones y
convierten el resultado en la respuesta. Así las reglas no dependen de HTTP
y también se pueden reutilizar desde scripts/sembrar.py.
"""
