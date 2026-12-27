import pymeshlab,numpy as np
def slim(P,T,goal,keep=None,sdf=None):
    """fewer triangles by quadric collapse, more of them where keep is near 1"""
    ms=pymeshlab.MeshSet(); q=np.ones(len(P)) if keep is None else .10+np.asarray(keep,float); ms.add_mesh(pymeshlab.Mesh(P.astype(float),T.astype(np.int32),v_scalar_array=q)); ms.meshing_decimation_quadric_edge_collapse(targetfacenum=int(goal),qualitythr=.4,preserveboundary=True,boundaryweight=3.,preservenormal=True,preservetopology=True,optimalplacement=True,planarquadric=True,planarweight=.002,qualityweight=keep is not None); m=ms.current_mesh(); return m.vertex_matrix(),m.face_matrix()
